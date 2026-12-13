vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true, silent = true })
vim.keymap.set("n", "<Esc>", "<cmd>close<cr>", { buffer = true, silent = true })

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
    .. "silent! execute 'nunmap <buffer> q' | silent! execute 'nunmap <buffer> <Esc>'"
