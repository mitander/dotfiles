return {
    "kevinhwang91/nvim-bqf",
    ft = "qf",
    opts = {
        auto_enable = true,
        magic_window = true,
        auto_resize_height = true,
        preview = {
            auto_preview = true,
            border_chars = { "│", "│", "─", "─", "╭", "╮", "╰", "╯", "█" },
            delay_syntax = 50,
            win_height = 15,
            win_vheight = 15,
            wrap = false,
        },
        func_map = {
            -- <Enter> and <CR> are the same key. Give it one action, not two aliases.
            open = "",
            openc = "<CR>",
        },
    },
}
