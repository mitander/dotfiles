local limits = require("mitander.buffer_limits")
local M = {}
local max_buffer_words = 5

-- The built-in . and w sources can limit matches, but not bytes scanned across splits.
function M.words(findstart, base)
    if findstart == 1 then
        local row, col = unpack(vim.api.nvim_win_get_cursor(0))
        local before = vim.api.nvim_buf_get_text(0, row - 1, 0, row - 1, col, {})[1]
        local path = vim.fn.match(before, [[\f*/\f*$]])
        if path >= 0 then
            return path
        end
        return vim.fn.match(before, [[\k\+$]])
    end
    if base:find("/", 1, true) then
        return vim.fn.getcompletion(base, "file", true)
    end

    local words, seen = {}, { [base] = true }
    for _, buf in ipairs(limits.completion_buffers()) do
        local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), " ")
        -- Split on non-keyword characters, using the editing buffer's 'iskeyword'.
        local candidates = {}
        for _, word in ipairs(vim.fn.split(text, [[\%#=1\k\@!.]])) do
            if not seen[word] then
                seen[word] = true
                candidates[#candidates + 1] = word
            end
        end
        local remaining = max_buffer_words - #words
        vim.list_extend(words, vim.fn.matchfuzzy(candidates, base, { limit = remaining }))
        if #words == max_buffer_words then
            break
        end
    end
    return words
end

-- Neovim prepends buffer matches when the server replies. Prefer the item that
-- carries snippet edits. A custom comparator also takes over LSP ranking.
local function prefer_lsp(a, b)
    local left = vim.tbl_get(a, "user_data", "nvim", "lsp", "completion_item")
    local right = vim.tbl_get(b, "user_data", "nvim", "lsp", "completion_item")
    if not left or not right then
        return left ~= nil
    end
    local x, y = a._fuzzy_score or 0, b._fuzzy_score or 0
    if x ~= y then
        return x > y
    end
    return (left.sortText or left.label) < (right.sortText or right.label)
end

local function selected()
    return vim.fn.complete_info({ "selected" }).selected >= 0
end

function M.setup()
    vim.opt.completeopt = "menuone,noselect,popup,fuzzy"
    vim.opt.complete = "Fv:lua.require'mitander.completion'.words"
    vim.opt.autocomplete = true
    vim.opt.autocompletedelay = 60

    -- Also covers clients started outside nvim-lspconfig, including Cargo.toml.
    vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(args)
            local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
            if client:supports_method("textDocument/completion", args.buf) then
                vim.lsp.completion.enable(true, client.id, args.buf, {
                    autotrigger = true,
                    cmp = prefer_lsp,
                })
                -- 'o' asks the omnifunc for partial identifiers, not just trigger characters.
                vim.bo[args.buf].complete = "o," .. vim.go.complete
            end
        end,
    })

    vim.keymap.set("i", "<C-Space>", function()
        return vim.fn.pumvisible() == 0 and "<C-n>" or ""
    end, { expr = true })
    for key, motion in pairs({ ["<C-j>"] = "<C-n>", ["<C-k>"] = "<C-p>" }) do
        vim.keymap.set("i", key, function()
            return vim.fn.pumvisible() == 1 and motion or key
        end, { expr = true })
    end
    vim.keymap.set("i", "<CR>", function()
        return selected() and "<C-y>" or "<CR>"
    end, { expr = true })
    vim.keymap.set("i", "<Tab>", function()
        if selected() then
            return "<C-y>"
        end
        if vim.snippet.active({ direction = 1 }) then
            return "<Cmd>lua vim.snippet.jump(1)<CR>"
        end
        return vim.fn.pumvisible() == 1 and "<C-n><C-y>" or "<Tab>"
    end, { expr = true })
end

return M
