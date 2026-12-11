local uv = vim.uv
local zls_bin = vim.fn.expand("~/.local/bin/zls")

local function project_zig_root(root)
    return vim.fs.root(root, function(name, path)
        return name == "zig"
            and uv.fs_stat(path .. "/zig/zig") ~= nil
            and uv.fs_stat(path .. "/zig/lib") ~= nil
    end)
end

local function zls_root_dir(bufnr, on_dir)
    local root = vim.fs.root(bufnr, { ".git", "build.zig" })
    if not root then
        local name = type(bufnr) == "number" and vim.api.nvim_buf_get_name(bufnr) or bufnr
        root = name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
    end

    if project_zig_root(root) or vim.fn.executable("zig") == 1 then
        on_dir(root)
    end
end

return {
    "neovim/nvim-lspconfig",

    -- Match the pinned server filetypes without loading LSP for plain text.
    ft = {
        "astro",
        "c",
        "cpp",
        "cs",
        "cuda",
        "gleam",
        "go",
        "gomod",
        "gotmpl",
        "gowork",
        "htmlangular",
        "javascript",
        "javascriptreact",
        "json",
        "jsonc",
        "lua",
        "markdown",
        "markdown.mdx",
        "objc",
        "objcpp",
        "python",
        "roc",
        "rust",
        "svelte",
        "typescript",
        "typescriptreact",
        "vue",
        "zig",
        "zir",
    },
    init = function()
        vim.api.nvim_create_user_command("LspLog", function()
            vim.cmd.tabnew(vim.lsp.log.get_filename())
        end, { desc = "Open the LSP client log" })
    end,
    opts = {
        servers = {
            gopls = {},
            gleam = {},
            roc_ls = {
                cmd = { "roc", "experimental-lsp" },
                root_markers = { "main.roc", ".git" },
            },
            jsonls = {},
            marksman = {},
            clangd = {},
            pyright = {},
            roslyn_ls = {
                settings = {
                    -- lspconfig analyzes the whole solution in the background, which keeps a
                    -- large solution's CPU busy. Diagnose open files, like VS Code.
                    ["csharp|background_analysis"] = {
                        dotnet_analyzer_diagnostics_scope = "openFiles",
                        dotnet_compiler_diagnostics_scope = "openFiles",
                    },
                },
                -- Roslyn ships with server GC: a heap and collector thread per core. The
                -- workstation GC suits an editor process and needs far less memory.
                cmd_env = { DOTNET_gcServer = "0" },
            },
            ruff = {},
            ts_ls = {},
            eslint = {},
            oxlint = {},
            biome = {},
            zls = {
                cmd = { zls_bin },
                root_dir = zls_root_dir,
                before_init = function(_, config)
                    local root = project_zig_root(config.root_dir or vim.fn.getcwd())
                    if root then
                        config.settings.zls.zig_exe_path = root .. "/zig/zig"
                        config.settings.zls.zig_lib_path = root .. "/zig/lib"
                    end
                end,
                settings = {
                    zls = {
                        enable_build_on_save = false,
                        enable_ast_check_diagnostics = false,
                        skip_std_references = true,
                        enable_autofix = false,
                        enable_import_completion = true,
                        enable_semantic_tokens = true,
                        enable_snippets = true,
                        enable_function_snippets = true,
                        enable_argument_placeholders = true,
                        warn_style = false,
                        highlight_global_var_declarations = false,
                    },
                },
            },
            lua_ls = {
                settings = {
                    Lua = {
                        workspace = {
                            checkThirdParty = false,
                            -- LuaLS skips diagnostics in library files.
                            library = {
                                vim.env.VIMRUNTIME .. "/lua",
                                vim.fn.stdpath("data") .. "/lazy/lazy.nvim/lua",
                            },
                        },
                    },
                },
            },
        },
    },
    config = function(_, opts)
        vim.diagnostic.config({
            virtual_text = true,
            severity_sort = true,
            float = { border = "single" },
        })

        local group = vim.api.nvim_create_augroup("LspSetup", { clear = true })

        vim.api.nvim_create_autocmd("LspAttach", {
            group = group,
            callback = function(args)
                local function map(lhs, rhs, desc)
                    vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
                end

                local function qf_references()
                    vim.lsp.buf.references(nil, { loclist = false })
                end

                local function qf_implementations()
                    vim.lsp.buf.implementation({ loclist = false })
                end

                local function fzf_lsp(method, fallback)
                    return function()
                        local ok, fzf_lua = pcall(require, "fzf-lua")
                        if ok and fzf_lua[method] then
                            fzf_lua[method]({ resume = true, jump1 = false })
                        else
                            fallback()
                        end
                    end
                end

                map("ga", vim.lsp.buf.code_action, "Code action")
                map("<leader>ca", vim.lsp.buf.code_action, "Code action")
                map("gr", fzf_lsp("lsp_references", qf_references), "Find references")
                map("gR", qf_references, "References in quickfix")
                map("gd", vim.lsp.buf.definition, "Go to definition")
                map(
                    "gi",
                    fzf_lsp("lsp_implementations", qf_implementations),
                    "Find implementations"
                )
                map("gI", qf_implementations, "Implementations in quickfix")
                map("go", vim.diagnostic.open_float, "Line diagnostics")
                map("<leader>rn", vim.lsp.buf.rename, "Rename symbol")
                map("<leader>s", vim.lsp.buf.signature_help, "Signature help")
                map("K", function()
                    vim.lsp.buf.hover({ border = "single" })
                end, "Hover documentation")
                map("<leader>i", function()
                    vim.lsp.inlay_hint.enable(
                        not vim.lsp.inlay_hint.is_enabled({ bufnr = args.buf }),
                        { bufnr = args.buf }
                    )
                end, "Toggle inlay hints")
            end,
        })

        local oxlint_discovered_configs =
            { ".oxlintrc.json", ".oxlintrc.jsonc", "oxlint.config.ts", "oxlint.config.mts" }
        -- JavaScript configs need an explicit configPath.
        local oxlint_explicit_configs =
            { "oxlint.config.js", "oxlint.config.mjs", "oxlint.config.cjs" }

        local markers = vim.list_extend(oxlint_discovered_configs, oxlint_explicit_configs)
        local oxlint_root_dir = assert(vim.lsp.config.oxlint.root_dir)
        opts.servers.oxlint.root_dir = function(bufnr, on_dir)
            local root = vim.fs.root(bufnr, markers)
            if root then
                on_dir(root)
                return
            end
            oxlint_root_dir(bufnr, function(upstream_root)
                -- Calling on_dir(nil) would start oxlint even in projects that don't use it.
                if upstream_root then
                    on_dir(upstream_root)
                end
            end)
        end

        -- Type-aware linting needs the project's tsgolint.
        local oxlint_before_init = assert(vim.lsp.config.oxlint.before_init)
        opts.servers.oxlint.before_init = function(params, config)
            local root = config.root_dir
            for _, name in ipairs(root and oxlint_explicit_configs or {}) do
                if uv.fs_stat(vim.fs.joinpath(root, name)) then
                    local tsgolint = vim.fs.joinpath(root, "node_modules/.bin/tsgolint")
                    config.settings = vim.tbl_extend("keep", config.settings or {}, {
                        configPath = name,
                        typeAware = vim.fn.executable(tsgolint) == 1 or nil,
                    })
                    break
                end
            end
            oxlint_before_init(params, config)
        end

        -- Biome runs only as the repository's pinned version. Before `pnpm install`, a PATH fallback
        -- would either be missing or lint with different rules.
        local biome_root_dir = assert(vim.lsp.config.biome.root_dir)
        opts.servers.biome.root_dir = function(bufnr, on_dir)
            biome_root_dir(bufnr, function(root)
                local pinned = root and vim.fs.joinpath(root, "node_modules/.bin/biome")
                if pinned and vim.fn.executable(pinned) == 1 then
                    on_dir(root)
                end
            end)
        end

        for server, server_opts in pairs(opts.servers) do
            vim.lsp.config(server, server_opts)
            vim.lsp.enable(server)
        end
    end,
}
