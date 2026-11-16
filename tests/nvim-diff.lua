-- Run with: nvim --clean --headless -l tests/nvim-diff.lua [diffbandit.nvim directory]
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local spec = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/diffbandit.lua")
assert(vim.tbl_contains(spec.cmd, "DiffBanditClose"), "public close command must lazy-load")
vim.g.mapleader = " "
for _, key in ipairs(spec.keys) do
    vim.keymap.set("n", key[1], key[2])
end
assert(vim.fn.maparg(" gq", "n") == "<Cmd>DiffBanditClose<CR>", "close through the public command")

if arg[1] then
    vim.opt.rtp:prepend(arg[1])
    spec.config()
    dofile(arg[1] .. "/plugin/diffbandit.lua")
    local diffbandit = require("diffbandit")
    local origin = vim.api.nvim_get_current_tabpage()
    vim.cmd.normal(" gq")
    assert(vim.api.nvim_get_current_tabpage() == origin, "closing an absent view must be harmless")

    local left, right = vim.api.nvim_create_buf(false, true), vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(left, 0, -1, false, { "left" })
    vim.api.nvim_buf_set_lines(right, 0, -1, false, { "right" })
    assert(diffbandit.buffers(left, right))
    local review = vim.api.nvim_get_current_tabpage()
    assert(review ~= origin and diffbandit.has_session(), "review must own a separate tab")
    vim.cmd.normal(" gq")
    assert(not vim.api.nvim_tabpage_is_valid(review), "close must retire the review tab")
    assert(vim.api.nvim_get_current_tabpage() == origin, "close must restore the source tab")
    assert(not diffbandit.has_session(), "close must retire the review session")
end
print("PASS: public DiffBandit close" .. (arg[1] and " and installed review lifecycle" or ""))
vim.cmd("qa!")
