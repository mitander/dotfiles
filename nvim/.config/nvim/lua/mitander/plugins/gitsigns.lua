return {
    "lewis6991/gitsigns.nvim",
    event = "BufReadPre",
    opts = {
        signs = {
            add = { text = "▎" },
            change = { text = "▎" },
            delete = { text = "▎" },
            topdelete = { text = "▎" },
            changedelete = { text = "▎" },
        },
        attach_to_untracked = true,
        preview_config = { border = "single" },
    },
    config = function(_, opts)
        local gitsigns = require("gitsigns")
        gitsigns.setup(opts)

        local function jump_change(direction)
            local state = package.loaded["diffbandit.state"]
            local session = state and state.sessions[vim.api.nvim_get_current_tabpage()]
            local method = direction == "next" and "goto_next_chunk" or "goto_prev_chunk"

            if session and type(session[method]) == "function" then
                session[method](session)
                return
            end

            if session and type(session.goto_diff) == "function" then
                session:goto_diff(direction == "next" and 1 or -1)
                return
            end

            gitsigns.nav_hunk(direction)
        end

        vim.keymap.set("n", "gp", gitsigns.preview_hunk_inline)
        vim.keymap.set("n", "g.", gitsigns.toggle_signs)
        vim.keymap.set("n", "[g", function()
            jump_change("prev")
        end, { desc = "Previous Git change" })
        vim.keymap.set("n", "]g", function()
            jump_change("next")
        end, { desc = "Next Git change" })
        vim.keymap.set("n", "g,", gitsigns.toggle_current_line_blame)
        vim.keymap.set("n", "gl", gitsigns.blame_line)
        vim.keymap.set("n", "<leader><bs>", gitsigns.reset_hunk)
    end,
}
