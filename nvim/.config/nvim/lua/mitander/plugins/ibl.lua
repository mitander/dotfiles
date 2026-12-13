return {
    "lukas-reineke/indent-blankline.nvim",
    event = { "BufReadPost", "BufNewFile" },
    main = "ibl",
    opts = {
        debounce = 100,
        indent = { tab_char = "▎" },
        scope = { enabled = false },
        exclude = {
            filetypes = { "lazy", "notify", "oil", "qf", "terminal", "trouble" },
        },
    },
}
