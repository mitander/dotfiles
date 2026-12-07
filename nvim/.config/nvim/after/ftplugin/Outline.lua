-- The next tab stop is outside the 34-column pane, so long names take priority.
vim.bo.tabstop = 22

-- The editor hides cursorline on WinLeave. Keep it on in the code window
-- while Symbols controls its cursor, without highlighting other splits.
local preview_win
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
    buffer = 0,
    callback = function()
        local sidebar = require("outline")._get_sidebar(false)
        if sidebar and sidebar:has_code_win() and not vim.wo[sidebar.code.win].cursorline then
            preview_win = sidebar.code.win
            vim.wo[preview_win].cursorline = true
        end
    end,
})
vim.api.nvim_create_autocmd({ "BufLeave", "WinLeave" }, {
    buffer = 0,
    callback = function()
        if preview_win and vim.api.nvim_win_is_valid(preview_win) then
            vim.wo[preview_win].cursorline = false
        end
        preview_win = nil
    end,
})

-- Move the selected symbol, not just the viewport, so Outline previews it in code.
local function browse(wheel, motion)
    vim.keymap.set("n", wheel, function()
        return vim.fn.getmousepos().winid == vim.api.nvim_get_current_win() and motion or wheel
    end, { buffer = true, expr = true, silent = true })
end
browse("<ScrollWheelDown>", "j")
browse("<ScrollWheelUp>", "k")
