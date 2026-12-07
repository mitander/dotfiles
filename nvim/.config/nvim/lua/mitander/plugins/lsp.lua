local uv = vim.uv
local zls_bin = vim.fn.expand("~/.local/bin/zls")

local function project_zig_root(root)
    local project_root = vim.fs.root(root, function(name, path)
        if name == "zig" then
            local local_zig = path .. "/zig/zig"
            local local_zig_lib = path .. "/zig/lib"
            return uv.fs_stat(local_zig) ~= nil and uv.fs_stat(local_zig_lib) ~= nil
        end
        return false
    end)

    if project_root then
        return project_root, project_root .. "/zig/zig", project_root .. "/zig/lib"
    end
end

local function add_project_zig(config, root_dir)
    local root = root_dir or config.root_dir or vim.fn.getcwd()
    local _, local_zig, local_zig_lib = project_zig_root(root)

    config.settings = config.settings or {}
    config.settings.zls = config.settings.zls or {}

    if local_zig then
        config.settings.zls.zig_exe_path = local_zig
    end

    if local_zig_lib then
        config.settings.zls.zig_lib_path = local_zig_lib
    end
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

    -- Match the pinned server filetypes without loading LSP/completion for plain text.
    ft = {
        "astro",
        "c",
        "cpp",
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
        -- nvim-lspconfig omits its legacy commands when Neovim provides :lsp.
        vim.api.nvim_create_user_command("LspLog", function()
            vim.cmd.tabnew(vim.lsp.log.get_filename())
        end, { desc = "Open the LSP client log" })
    end,
    opts = {
        capabilities = vim.lsp.protocol.make_client_capabilities(),
        flags = {
            debounce_text_changes = 150,
        },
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
            ruff = {},
            ts_ls = {},
            eslint = {},
            oxlint = {},
            zls = {
                cmd = { zls_bin },
                root_dir = zls_root_dir,
                on_new_config = add_project_zig,
                before_init = function(_, config)
                    add_project_zig(config, config.root_dir)
                end,
                settings = {
                    zls = {
                        -- Keep ZLS useful, but avoid expensive/version-sensitive project checks by default.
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
                            -- Workspace source is not a library: it must still receive diagnostics.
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
        local ok, blink = pcall(require, "blink.cmp")
        if ok then
            opts.capabilities = vim.tbl_deep_extend(
                "force",
                vim.lsp.protocol.make_client_capabilities(),
                blink.get_lsp_capabilities()
            )
        end

        vim.diagnostic.config({
            virtual_text = true,
            update_in_insert = false,
            underline = true,
            severity_sort = true,
            float = { border = "single" },
        })

        local group = vim.api.nvim_create_augroup("LspSetup", { clear = true })

        vim.api.nvim_create_autocmd("LspAttach", {
            pattern = "*",
            group = group,
            callback = function(args)
                local function map(mode, lhs, rhs, desc)
                    vim.keymap.set(
                        mode,
                        lhs,
                        rhs,
                        { buffer = args.buf, remap = false, desc = desc }
                    )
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

                map("i", "<c-s>", vim.lsp.buf.signature_help, "Signature help")
                map("n", "ga", vim.lsp.buf.code_action, "Code action")
                map("n", "<leader>ca", vim.lsp.buf.code_action, "Code action")
                map("n", "gr", fzf_lsp("lsp_references", qf_references), "Find references")
                map("n", "gR", qf_references, "References in quickfix")
                map("n", "gd", vim.lsp.buf.definition, "Go to definition")
                map(
                    "n",
                    "gi",
                    fzf_lsp("lsp_implementations", qf_implementations),
                    "Find implementations"
                )
                map("n", "gI", qf_implementations, "Implementations in quickfix")
                map("n", "go", vim.diagnostic.open_float, "Line diagnostics")
                map("n", "<leader>d", vim.diagnostic.setloclist, "Buffer diagnostics")
                map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
                map("n", "<leader>s", vim.lsp.buf.signature_help, "Signature help")
                map("n", "K", function()
                    vim.lsp.buf.hover({ border = "single" })
                end, "Hover documentation")
                map("n", "[d", function()
                    vim.diagnostic.jump({ count = -1 })
                end, "Previous diagnostic")
                map("n", "]d", function()
                    vim.diagnostic.jump({ count = 1 })
                end, "Next diagnostic")
                map("n", "<leader>i", function()
                    vim.lsp.inlay_hint.enable(
                        not vim.lsp.inlay_hint.is_enabled({ bufnr = args.buf }),
                        { bufnr = args.buf }
                    )
                end, "Toggle inlay hints")
            end,
        })

        -- Upstream oxlint misses oxlint.config.js and calls on_dir(nil) when no marker is found,
        -- which starts a PATH oxlint in every JS/TS buffer. Prefer the config file's directory so
        -- the project-local node_modules/.bin/oxlint is used, and skip projects without oxlint.
        local oxlint_discovered_configs =
            { ".oxlintrc.json", ".oxlintrc.jsonc", "oxlint.config.ts", "oxlint.config.mts" }
        -- oxlint only reads these when named explicitly (`oxlint -c`, LSP `configPath`).
        local oxlint_explicit_configs =
            { "oxlint.config.js", "oxlint.config.mjs", "oxlint.config.cjs" }

        local oxlint_root_dir = vim.lsp.config.oxlint.root_dir
        opts.servers.oxlint.root_dir = function(bufnr, on_dir)
            local root = vim.fs.root(
                bufnr,
                vim.list_extend(vim.list_slice(oxlint_discovered_configs), oxlint_explicit_configs)
            )
            if root then
                on_dir(root)
                return
            end
            oxlint_root_dir(bufnr, function(upstream_root)
                if upstream_root then
                    on_dir(upstream_root)
                end
            end)
        end

        -- Match the project's `oxlint -c <config> --type-aware` scripts for configs the server
        -- cannot discover. Type-aware linting needs the project's tsgolint.
        local oxlint_before_init = vim.lsp.config.oxlint.before_init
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

        local defaults = {
            capabilities = opts.capabilities,
            flags = opts.flags,
        }

        for server, server_opts in pairs(opts.servers) do
            vim.lsp.config(server, vim.tbl_deep_extend("force", defaults, server_opts))
            vim.lsp.enable(server)
        end
    end,
}
