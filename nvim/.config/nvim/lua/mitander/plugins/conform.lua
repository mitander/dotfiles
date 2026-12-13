local dprint_configs = { "dprint.json", ".dprint.json", "dprint.jsonc", ".dprint.jsonc" }

local function dprint_root(dirname)
    -- Equal priority: a nested .dprint.jsonc beats a parent dprint.json.
    return vim.fs.root(dirname, { dprint_configs })
end

-- Use Prettier where configured and fall back to dprint.
local prettier_or_dprint = { "prettierd", "dprint", stop_after_first = true }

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
            javascript = prettier_or_dprint,
            typescript = prettier_or_dprint,
            javascriptreact = prettier_or_dprint,
            typescriptreact = prettier_or_dprint,
            json = prettier_or_dprint,
            jsonc = prettier_or_dprint,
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
            -- dprint uses nixfmt, not Alejandra.
            nix = { "alejandra" },
        },
        default_format_opts = {
            lsp_format = "never",
        },
        -- Use <leader>f if formatting times out on save.
        format_on_save = { timeout_ms = 500 },
        formatters = {
            roc = { args = { "fmt", "--stdin" } },
            fish_indent = { command = vim.fn.expand("~/.nix-profile/bin/fish_indent") },
            goimports = { prepend_args = { "-local", "github.com" } },
            prettierd = { require_cwd = true },
            zigfmt = {
                command = function(_, ctx)
                    local root = vim.fs.root(ctx.buf, { "build.zig", ".git" }) or vim.fn.getcwd()
                    local command = root .. "/zig/zig"
                    return vim.fn.executable(command) == 1 and command or "zig"
                end,
            },
            dprint = {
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
