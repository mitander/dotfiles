vim.opt_local.textwidth = 100
vim.opt_local.colorcolumn = "100"

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
    .. "setlocal textwidth< colorcolumn<"
