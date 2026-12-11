local dprint_configs = { "dprint.json", ".dprint.json", "dprint.jsonc", ".dprint.jsonc" }
local biome_configs = { "biome.json", "biome.jsonc", ".biome.json", ".biome.jsonc" }

local function dprint_root(dirname)
    -- Equal priority: a nested .dprint.jsonc beats a parent dprint.json.
    return vim.fs.root(dirname, { dprint_configs })
end

-- A Biome repository owns its style. Before `pnpm install` provides its pinned Biome, leave the
-- buffer unformatted rather than rewrite it with the dprint defaults.
local function dprint_owns_style(dirname)
    return dprint_root(dirname) ~= nil
        or vim.fs.find(biome_configs, { path = dirname, upward = true })[1] == nil
end

-- Use Prettier where configured and fall back to dprint.
local prettier_or_dprint = { "prettierd", "dprint", stop_after_first = true }
-- Biome formats only the languages it supports, with the version the repository pins.
local biome_prettier_or_dprint = { "biome", "prettierd", "dprint", stop_after_first = true }

return {
    "stevearc/conform.nvim",
    event = { "BufWritePre" },
    cmd = { "ConformInfo" },
    keys = {
        {
            "<leader>f",
            function()
                require("conform").format({ async = true })
            end,
            mode = { "n", "v" },
            desc = "Format buffer",
        },
    },
    opts = {
        notify_no_formatters = false,
        formatters_by_ft = {
            lua = { "stylua" },
            python = { "ruff_organize_imports", "ruff_format" },
            zig = { "zigfmt" },
            rust = { "rustfmt" },
            go = { "gofmt", "goimports" },
            gleam = { "gleam" },
            roc = { "roc" },
            javascript = biome_prettier_or_dprint,
            typescript = biome_prettier_or_dprint,
            javascriptreact = biome_prettier_or_dprint,
            typescriptreact = biome_prettier_or_dprint,
            json = biome_prettier_or_dprint,
            jsonc = biome_prettier_or_dprint,
            yaml = prettier_or_dprint,
            markdown = prettier_or_dprint,
            html = prettier_or_dprint,
            css = prettier_or_dprint,
            scss = prettier_or_dprint,
            c = { "clang_format" },
            cpp = { "clang_format" },
            sh = { "dprint" },
            bash = { "dprint" },
            zsh = { "dprint" },
            fish = { "fish_indent" },
            toml = { "dprint" },
            -- No repository formatter. The LSP formats with the repository's .editorconfig.
            cs = { lsp_format = "prefer" },
            -- dprint uses nixfmt, not Alejandra.
            nix = { "alejandra" },
        },
        default_format_opts = {
            lsp_format = "never",
        },
        -- Roslyn needs about half a second for the largest hand-written C# files. Use <leader>f if
        -- formatting still times out on save.
        format_on_save = { timeout_ms = 1000 },
        formatters = {
            roc = { args = { "fmt", "--stdin" } },
            fish_indent = { command = vim.fn.expand("~/.nix-profile/bin/fish_indent") },
            goimports = { prepend_args = { "-local", "github.com" } },
            prettierd = { require_cwd = true },
            -- Unavailable without a Biome config, so other repositories keep their formatters.
            biome = { require_cwd = true },
            zigfmt = {
                command = function(_, ctx)
                    local root = vim.fs.root(ctx.buf, { "build.zig", ".git" }) or vim.fn.getcwd()
                    local command = root .. "/zig/zig"
                    return vim.fn.executable(command) == 1 and command or "zig"
                end,
            },
            dprint = {
                condition = function(_, ctx)
                    return dprint_owns_style(ctx.dirname)
                end,
                command = function(self, ctx)
                    local root = dprint_root(ctx.dirname)
                    local pinned = root and root .. "/.dev-tools/bin/dprint"
                    if pinned and vim.fn.executable(pinned) == 1 then
                        return pinned
                    end
                    return require("conform.util").from_node_modules("dprint")(self, ctx)
                end,
                -- dprint rejects absolute paths before the first save.
                args = { "fmt", "--stdin", "$RELATIVE_FILEPATH" },
                cwd = function(_, ctx)
                    return dprint_root(ctx.dirname) or ctx.dirname
                end,
            },
        },
    },
    init = function()
        vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"
    end,
}
