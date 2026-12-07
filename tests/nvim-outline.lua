-- Run with: scripts/check files
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local config = root .. "/nvim/.config/nvim"
vim.opt.rtp:prepend(arg[1])
vim.opt.rtp:prepend(arg[2])
vim.opt.rtp:append(config .. "/after")
vim.cmd("filetype plugin on")

local function symbol(name, kind, line, children)
    local pos = { line = line, character = 0 }
    local range = { start = pos, ["end"] = pos }
    return {
        name = name,
        kind = kind,
        detail = "signature",
        range = { start = pos, ["end"] = children and children[#children].range["end"] or pos },
        selectionRange = range,
        children = children,
    }
end

local long_name = "a_long_but_still_visible_name"
package.preload["outline/providers/fixture"] = function()
    return {
        name = "fixture",
        supports_buffer = function()
            return true
        end,
        request_symbols = function(callback, opts)
            callback({
                symbol("Client", "Struct", 0, { symbol("connect", "Method", 1) }),
                symbol("LIMIT", "Constant", 2),
                symbol(long_name, "Function", 3),
            }, opts)
        end,
    }
end
local spec = dofile(config .. "/lua/mitander/plugins/outline.lua")
spec.opts.providers = { priority = { "fixture" } }
spec.config(nil, spec.opts)
local status = dofile(config .. "/lua/mitander/plugins/lualine.lua").opts()
local lualine = require("lualine")
lualine.setup({ options = { theme = "auto" }, extensions = status.extensions })

local api = vim.api
local source = api.nvim_get_current_buf()
api.nvim_buf_set_lines(source, 0, -1, false, { "Client", "connect", "LIMIT", long_name })
local code_win = api.nvim_get_current_win()
api.nvim_win_set_cursor(code_win, { 3, 0 })
vim.cmd.OutlineOpen()
assert(
    vim.wait(1000, function()
        return vim.bo.filetype == "Outline" and api.nvim_buf_line_count(0) == 3
    end),
    "expected three folded root symbols"
)
local win = api.nvim_get_current_win()
local function row(line)
    vim.cmd.redraw()
    local origin = vim.fn.win_screenpos(win)
    local cells = {}
    for col = 0, api.nvim_win_get_width(win) - 1 do
        cells[#cells + 1] = vim.fn.screenstring(origin[1] + line - 1, origin[2] + col)
    end
    return table.concat(cells)
end
local function label_column(line, label)
    local text = row(line)
    local start = assert(text:find(label, 1, true), text)
    return vim.fn.strdisplaywidth(text:sub(1, start - 1)) + 1
end
local column = label_column(1, "struct")
assert(row(2):match("^%s*LIMIT%s+const%s*$"), row(2))
assert(label_column(2, "const") == column)
assert(vim.trim(row(3)) == long_name, row(3))
for _, focused in ipairs({ true, false }) do
    vim.g.actual_curwin = focused and win or -1
    assert(
        vim.trim(api.nvim_eval_statusline(lualine.statusline(focused), { winid = win }).str)
            == "Symbols"
    )
end
local outline_buf = api.nvim_get_current_buf()
vim.cmd.OutlineFocusCode()
local function follow_line(line, expected_rows)
    api.nvim_win_set_cursor(code_win, { line, 0 })
    vim.cmd.doautocmd("CursorMoved")
    assert(
        vim.wait(1000, function()
            return api.nvim_buf_line_count(outline_buf) == expected_rows
        end),
        "outline did not follow source line " .. line
    )
end
follow_line(2, 4)
follow_line(3, 3)
follow_line(2, 4)
assert(label_column(2, "fn") == column and row(2):find("connect", 1, true), row(2))
local colors = {}
for _, mark in ipairs(api.nvim_buf_get_extmarks(outline_buf, -1, 0, -1, { details = true })) do
    local chunks = mark[4].virt_text
    if chunks then
        colors[vim.trim(chunks[1][1])] = chunks[1][2]
    end
end
assert(colors.struct == "Structure" and colors.fn == "Function" and colors.const == "Constant")

local origin = vim.fn.win_screenpos(win)
for _, action in ipairs({ "press", "release" }) do
    api.nvim_input_mouse("left", action, "", 0, origin[1] + 1, origin[2] + 3)
    -- A headless Lua script has no normal-mode input loop to dispatch the click.
    api.nvim_feedkeys(vim.fn.getcharstr(), "mx", false)
end
assert(
    vim.wait(1000, function()
        return api.nvim_get_current_buf() == source and api.nvim_win_get_cursor(0)[1] == 3
    end),
    "clicking LIMIT did not jump to its source"
)
vim.cmd.OutlineFocusOutline()
vim.cmd("normal! G")
for _, direction in ipairs({ "up", "down" }) do
    api.nvim_input_mouse("wheel", direction, "", 0, origin[1], origin[2])
    api.nvim_feedkeys(vim.fn.getcharstr(), "mx", false)
    vim.cmd.doautocmd("CursorMoved")
    local selected = api.nvim_win_get_cursor(win)[1]
    assert(row(selected):find(direction == "up" and "LIMIT" or long_name, 1, true), row(selected))
    assert(api.nvim_get_current_win() == win, "wheel preview stole focus")
    assert(vim.wo[code_win].cursorline, "preview row must use the source window's cursorline")
    assert(not api.nvim_get_namespaces()._outline_nvim_flash, "preview must not flash")
    assert(api.nvim_win_get_cursor(code_win)[1] == (direction == "up" and 3 or 4))
end
vim.cmd.OutlineFocusCode()
follow_line(3, 3)
vim.cmd.OutlineFocusOutline()
vim.cmd("normal! gg")
vim.cmd.doautocmd("CursorMoved")
assert(api.nvim_buf_line_count(outline_buf) == 3, "browsing should not unfold Client")
assert(api.nvim_win_get_cursor(code_win)[1] == 1, "selecting Client should jump to its definition")
vim.cmd("normal l")
assert(row(2):find("connect", 1, true), "l should reveal the method")
vim.cmd("normal! j")
vim.cmd.doautocmd("CursorMoved")
assert(
    api.nvim_get_current_win() == win and api.nvim_win_get_cursor(code_win)[1] == 2,
    "j should preview without leaving Symbols"
)
vim.cmd("normal h")
assert(api.nvim_buf_line_count(outline_buf) == 3, "h should close Client")
vim.cmd.OutlineFocusCode()
assert(not vim.wo[code_win].cursorline, "restore the original cursorline option after browsing")
print("PASS: outline labels, pane title, active fold, mouse jump and steady wheel preview")
