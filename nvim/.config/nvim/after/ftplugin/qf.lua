-- Keep these overrides after the built-in ftplugin, scoped to this list buffer.
vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true, silent = true })
vim.keymap.set("n", "<Esc>", "<cmd>close<cr>", { buffer = true, silent = true })
-- bqf owns Enter so selecting and closing works for both quickfix and location lists.

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
    .. "silent! execute 'nunmap <buffer> q' | silent! execute 'nunmap <buffer> <Esc>'"
