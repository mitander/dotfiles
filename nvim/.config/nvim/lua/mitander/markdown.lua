local M = {}
local limits = require("mitander.buffer_limits")
local namespace = vim.api.nvim_create_namespace("mitander_markdown")
local callouts = {
    NOTE = { icon = "󰋽", color = "syntax_keyword", link = "DiagnosticInfo" },
    TIP = { icon = "󰌶", color = "green", link = "DiagnosticOk" },
    IMPORTANT = { icon = "󰅾", color = "syntax_property", link = "Special" },
    WARNING = { icon = "󰀪", color = "yellow", link = "DiagnosticWarn" },
    CAUTION = { icon = "󰳦", color = "yellow", link = "DiagnosticWarn" },
    ERROR = { icon = "󰅚", color = "yellow", link = "DiagnosticWarn" },
}

local function highlights()
    local flume = package.loaded.flume
    local colors = type(flume) == "table" and flume.is_active() and flume.colors or nil
    local headings = colors
            and {
                colors.syntax_function,
                colors.syntax_keyword,
                colors.syntax_type,
                colors.syntax_function,
                colors.blue,
                colors.muted,
            }
        or {}
    for level = 1, 6 do
        vim.api.nvim_set_hl(0, "@markup.heading." .. level .. ".markdown", {
            fg = headings[level],
            bold = true,
            link = not colors and "Title" or nil,
        })
    end
    for name, config in pairs(callouts) do
        vim.api.nvim_set_hl(0, "Markdown" .. name, {
            fg = colors and colors[config.color] or nil,
            bold = true,
            link = not colors and config.link or nil,
        })
    end
    vim.api.nvim_set_hl(0, "@markup.link.url.markdown_inline", { link = "Comment" })
end

local function decorate_quote(buf, quote)
    local row, col = quote:range()
    local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
    local marker, name = line:match("^>%s*()%[!([%a]+)%]", col + 1)
    name = name and name:upper()
    local callout = callouts[name]
    if not callout then
        return
    end
    local highlight = "Markdown" .. name
    local function overlay(marker_row, marker_col, text, end_col)
        vim.api.nvim_buf_set_extmark(buf, namespace, marker_row, marker_col, {
            end_col = end_col,
            hl_group = end_col and highlight,
            virt_text = { { text, highlight } },
            virt_text_pos = "overlay",
            hl_mode = "replace",
            priority = 150,
        })
    end

    local label = callout.icon .. " " .. name:sub(1, 1) .. name:sub(2):lower()
    -- Pad the label to cover [!NOTE] without shifting the text that follows.
    label = label .. string.rep(" ", math.max(0, #name + 3 - vim.fn.strdisplaywidth(label)))
    overlay(row, marker - 1, label, #line)

    local level = 1
    local parent = quote:parent()
    while parent do
        if parent:type() == "block_quote" then
            level = level + 1
        end
        parent = parent:parent()
    end
    local function markers(node)
        local kind = node:type()
        if kind == "block_quote_marker" or kind == "block_continuation" then
            local text = vim.treesitter.get_node_text(node, buf)
            local index = 0
            for position in text:gmatch("()>") do
                index = index + 1
                if
                    (kind == "block_quote_marker" and node:parent() == quote)
                    or (kind == "block_continuation" and index == level)
                then
                    local marker_row, marker_col = node:range()
                    overlay(marker_row, marker_col + position - 1, "│")
                    break
                end
            end
        end
        for child in node:iter_children() do
            -- Nested quotes still contain the outer `>` marker.
            markers(child)
        end
    end
    markers(quote)
end

function M.refresh(buf)
    if not vim.api.nvim_buf_is_loaded(buf) then
        return
    end
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    if
        vim.bo[buf].filetype ~= "markdown"
        or vim.b[buf].markdown_styling == false
        or limits.is_large(buf)
    then
        return
    end
    local parser = vim.treesitter.get_parser(buf, "markdown")
    if not parser then
        return
    end
    local query = vim.treesitter.query.parse("markdown", "(block_quote) @quote")
    -- Skip injected languages.
    for _, tree in ipairs(parser:parse(false) or {}) do
        for _, quote in query:iter_captures(tree:root(), buf) do
            decorate_quote(buf, quote)
        end
    end
end

local group = vim.api.nvim_create_augroup("mitander_markdown", { clear = true })
highlights()
vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = highlights })

function M.attach(buf)
    local function show_source()
        -- Native Treesitter queries also conceal code fences and URLs.
        for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            vim.wo[win].conceallevel = 0
        end
        M.refresh(buf)
    end
    show_source()
    vim.api.nvim_create_autocmd("BufWinEnter", { group = group, buf = buf, callback = show_source })
    vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave" }, {
        group = group,
        buf = buf,
        callback = function()
            M.refresh(buf)
        end,
    })
    vim.api.nvim_buf_create_user_command(buf, "MarkdownToggle", function()
        vim.b[buf].markdown_styling = vim.b[buf].markdown_styling == false
        M.refresh(buf)
    end, { desc = "Toggle Markdown callout styling (keep syntax highlighting)" })
    vim.keymap.set(
        "n",
        "<leader>vm",
        "<cmd>MarkdownToggle<cr>",
        { buffer = buf, desc = "Toggle Markdown callout styling" }
    )
end

function M.detach(buf)
    vim.api.nvim_clear_autocmds({ group = group, buf = buf })
    vim.keymap.del("n", "<leader>vm", { buffer = buf })
    vim.api.nvim_buf_del_user_command(buf, "MarkdownToggle")
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        vim.api.nvim_win_call(win, function()
            vim.cmd("setlocal conceallevel<")
        end)
    end
end

return M
