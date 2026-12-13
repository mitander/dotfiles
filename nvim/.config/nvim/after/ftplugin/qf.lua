vim.keymap.set("n", "<CR>", function()
    -- Native Enter honors 'switchbuf', so the destination may be in another tab.
    local list = vim.api.nvim_get_current_win()
    vim.cmd.normal({ vim.keycode("<CR>"), bang = true })
    if vim.api.nvim_get_current_win() ~= list and vim.api.nvim_win_is_valid(list) then
        vim.api.nvim_win_close(list, false)
    end
end, { buffer = true, desc = "Open result and close list" })
vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true, silent = true })
vim.keymap.set("n", "<Esc>", "<cmd>close<cr>", { buffer = true, silent = true })

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
    .. "silent! execute 'nunmap <buffer> <CR>' | silent! execute 'nunmap <buffer> q'"
    .. " | silent! execute 'nunmap <buffer> <Esc>'"
