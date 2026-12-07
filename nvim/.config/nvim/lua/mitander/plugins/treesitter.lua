local languages = {
    "go",
    "gleam",
    "roc",
    "erlang",
    "zig",
    "rust",
    "lua",
    "vim",
    "vimdoc",
    "python",
    "c",
    "cpp",
    "javascript",
    "typescript",
    "json",
    "toml",
    "yaml",
    "bash",
    "fish",
    "markdown",
    "markdown_inline",
    "comment",
}

local selections = {
    ["af"] = "@function.outer",
    ["if"] = "@function.inner",
    ["ac"] = "@class.outer",
    ["ic"] = "@class.inner",
    ["aa"] = "@parameter.outer",
    ["ia"] = "@parameter.inner",
}
local movements = {
    goto_next_start = {
        ["]f"] = "@function.outer",
        ["]c"] = "@class.outer",
    },
    goto_next_end = {
        ["]F"] = "@function.outer",
        ["]C"] = "@class.outer",
    },
    goto_previous_start = {
        ["[f"] = "@function.outer",
        ["[c"] = "@class.outer",
    },
    goto_previous_end = {
        ["[F"] = "@function.outer",
        ["[C"] = "@class.outer",
    },
}

return {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false,
    build = ":TSUpdate",
    cmd = { "TSUpdate", "TSInstall", "TSInstallConfigured" },
    dependencies = {
        { "nvim-treesitter/nvim-treesitter-textobjects", branch = "main" },
    },
    keys = {
        { "<leader>ti", "<cmd>checkhealth nvim-treesitter<cr>", desc = "Treesitter info" },
    },
    config = function()
        local treesitter = require("nvim-treesitter")
        treesitter.setup({})
        vim.api.nvim_create_user_command("TSInstallConfigured", function()
            treesitter.install(languages, { summary = true })
        end, { desc = "Install configured Treesitter parsers" })

        local group = vim.api.nvim_create_augroup("TreesitterStart", { clear = true })
        vim.api.nvim_create_autocmd("FileType", {
            group = group,
            callback = function(args)
                if require("mitander.buffer_limits").is_large(args.buf) then
                    return
                end

                local started = vim.treesitter.highlighter.active[args.buf] ~= nil
                    or pcall(vim.treesitter.start, args.buf)
                if started and vim.bo[args.buf].filetype ~= "python" then
                    vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                end
            end,
        })

        -- The main branch configures behavior only. Mappings use its explicit API.
        require("nvim-treesitter-textobjects").setup({
            select = { lookahead = true },
            move = { set_jumps = true },
        })
        for key, capture in pairs(selections) do
            vim.keymap.set({ "x", "o" }, key, function()
                require("nvim-treesitter-textobjects.select").select_textobject(
                    capture,
                    "textobjects"
                )
            end, { desc = "Select " .. capture })
        end
        for method, mappings in pairs(movements) do
            for key, capture in pairs(mappings) do
                vim.keymap.set({ "n", "x", "o" }, key, function()
                    require("nvim-treesitter-textobjects.move")[method](capture, "textobjects")
                end, { desc = method:gsub("_", " ") .. " " .. capture })
            end
        end
    end,
}
