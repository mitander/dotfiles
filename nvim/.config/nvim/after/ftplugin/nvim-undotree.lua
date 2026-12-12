vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true, nowait = true })
vim.b.undo_ftplugin = "silent! nunmap <buffer> q"
