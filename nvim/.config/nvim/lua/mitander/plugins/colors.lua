-- Home Manager sets this on hosts that develop Flume. Lazy keeps no lock entry for a local checkout.
local checkout = vim.env.FLUME_RUNTIME

return {
    "mitander/flume.nvim",
    dir = checkout,
    lazy = false,
    priority = 1000,
    config = function()
        require("flume").setup({
            -- Use mesa until the first :FlumeSync.
            schema = "mesa",
            follow_sync = true,
            dev = checkout ~= nil,
            transparent = false,
        })
    end,
}
