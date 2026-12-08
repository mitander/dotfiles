if vim.bo.filetype == "markdown" then
    require("mitander.markdown").attach(vim.api.nvim_get_current_buf())
    vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
        .. "lua require('mitander.markdown').detach(vim.api.nvim_get_current_buf())"
end
