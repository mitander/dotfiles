-- Run with: nvim --clean --headless -l tests/nvim-lsp.lua
-- Test tool ownership and LSP registration without plugins or language-server processes.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local config = root .. "/nvim/.config/nvim"
local lsp_config, lsp_enable = vim.lsp.config, vim.lsp.enable

local function spec(name)
    return dofile(config .. "/lua/mitander/plugins/" .. name .. ".lua")
end

local function check()
    local blink = spec("blink")
    assert(blink.version == "1.*", "completion must track stable 1.x, not experimental main")
    assert(blink.opts.completion.list.selection.preselect == false)
    assert(blink.opts.completion.list.selection.auto_insert == true)
    assert(vim.deep_equal(blink.opts.keymap["<CR>"], { "accept", "fallback" }))
    -- Cmdline <CR> must feed <C-]> so abbreviations expand, whether or not an item is accepted.
    local feedkeys = vim.api.nvim_feedkeys
    local fed = {}
    vim.api.nvim_feedkeys = function(keys)
        fed[#fed + 1] = keys
    end
    local cmdline_enter = blink.opts.cmdline.keymap["<CR>"][1]
    local accepted
    assert(cmdline_enter({
        accept = function(opts)
            accepted = opts
            return true
        end,
    }))
    assert(#fed == 0, "an accepted item must execute from the accept callback")
    accepted.callback()
    assert(cmdline_enter({
        accept = function() end,
    }))
    vim.api.nvim_feedkeys = feedkeys
    local enter = vim.keycode("<C-]><CR>")
    assert(vim.deep_equal(fed, { enter, enter }), "cmdline <CR> must expand abbreviations")

    -- <Tab> completes, and accepted directories keep their "/" so the menu reopens inside them.
    assert(blink.opts.sources.providers.path.opts.trailing_slash == true)
    assert(blink.opts.sources.providers.snippets.min_keyword_length == 1)
    local tab_calls = {}
    local function tab_with(snippet_active)
        return blink.opts.keymap["<Tab>"][1]({
            snippet_active = function()
                return snippet_active
            end,
            accept = function()
                tab_calls[#tab_calls + 1] = "accept"
                return true
            end,
            select_and_accept = function()
                tab_calls[#tab_calls + 1] = "select_and_accept"
                return true
            end,
        })
    end
    assert(tab_with(false) and tab_with(true))
    assert(
        vim.deep_equal(tab_calls, { "select_and_accept", "accept" }),
        "<Tab> must only accept an explicit selection inside a snippet"
    )
    assert(blink.opts.keymap["<Tab>"][2] == "snippet_forward")
    local cmdline = blink.opts.cmdline
    assert(vim.deep_equal(cmdline.sources, { "cmdline" }))
    assert(
        cmdline.completion.list.selection.preselect == false,
        "a pasted command must run as typed, not as the first candidate"
    )
    assert(
        vim.deep_equal(
            cmdline.keymap["<Tab>"],
            { "select_and_accept", "show_and_insert_or_accept_single" }
        )
    )

    local configured, enabled = {}, {}
    local capabilities =
        { textDocument = { completion = { completionItem = { snippetSupport = true } } } }
    package.loaded["blink.cmp"] = {
        get_lsp_capabilities = function()
            return capabilities
        end,
    }
    -- lsp.lua wraps nvim-lspconfig's oxlint defaults, so the stub also exposes them by name.
    local upstream_oxlint = {
        root_dir = function(_, on_dir)
            on_dir(nil)
        end,
        before_init = function(_, config)
            config.upstream_before_init = true
        end,
    }
    vim.lsp.config = setmetatable({ oxlint = upstream_oxlint }, {
        __call = function(_, name, opts)
            configured[name] = opts
        end,
    })
    vim.lsp.enable = function(name)
        enabled[name] = true
    end
    vim.g.mapleader = " "
    local lsp = spec("lsp")
    lsp.config(nil, lsp.opts)
    assert(
        configured.ts_ls and enabled.ts_ls,
        "TypeScript must use the installed ts_ls configuration"
    )
    assert(not configured.tsc and not enabled.tsc)

    local oxlint = configured.oxlint
    local function oxlint_root(file)
        local buf = vim.fn.bufadd(file)
        local found = {}
        oxlint.root_dir(buf, function(dir)
            found[#found + 1] = dir
        end)
        vim.api.nvim_buf_delete(buf, { force = true })
        return found
    end
    local explicit = vim.fn.tempname()
    vim.fn.mkdir(explicit .. "/src", "p")
    vim.fn.writefile({}, explicit .. "/oxlint.config.js")
    explicit = vim.uv.fs_realpath(explicit)
    assert(
        vim.deep_equal(oxlint_root(explicit .. "/src/a.ts"), { explicit }),
        "oxlint must root at an explicit oxlint.config.js"
    )
    local bare = vim.fn.tempname()
    vim.fn.mkdir(bare, "p")
    assert(#oxlint_root(bare .. "/a.ts") == 0, "projects without oxlint must not start a server")
    local oxlint_config = { root_dir = explicit }
    oxlint.before_init({}, oxlint_config)
    assert(oxlint_config.settings.configPath == "oxlint.config.js")
    assert(oxlint_config.upstream_before_init, "upstream oxlint initialization must still run")
    vim.fn.delete(explicit, "rf")
    vim.fn.delete(bare, "rf")
    assert(vim.tbl_contains(lsp.ft, "markdown"), "Markdown must trigger LSP loading")
    assert(vim.tbl_contains(lsp.ft, "markdown.mdx"), "MDX must trigger LSP loading")
    assert(not vim.tbl_contains(lsp.ft, "text"), "plain text must not trigger LSP loading")
    assert(configured.marksman and enabled.marksman, "Markdown must use Marksman")
    assert(configured.lua_ls.capabilities.textDocument.completion.completionItem.snippetSupport)
    assert(
        not configured.rust_analyzer and not enabled.rust_analyzer,
        "Rust must have one LSP owner"
    )

    local rust = spec("rust")
    assert(rust.lazy == false and rust.version == "^9")
    rust.init()
    assert(type(vim.g.rustaceanvim) == "function", "Rust completion must initialize on demand")
    local rust_opts = vim.g.rustaceanvim()
    assert(rust_opts.server.capabilities.textDocument.completion.completionItem.snippetSupport)
    assert(not rust_opts.server.lspmux.enable)
    assert(not rust_opts.dap.autoload_configurations)
    assert(rust_opts.tools.test_executor == "background")

    local bufnr = vim.api.nvim_get_current_buf()
    local hints = {}
    vim.lsp.inlay_hint.enable = function(enable, opts)
        assert(opts.bufnr == bufnr)
        hints[#hints + 1] = enable
    end
    vim.lsp.inlay_hint.is_enabled = function(opts)
        assert(opts.bufnr == bufnr)
        return hints[#hints] or false
    end
    rust_opts.server.on_attach({}, bufnr)
    assert(#hints == 0, "Rust attachment must leave hints disabled by default")
    vim.api.nvim_exec_autocmds("LspAttach", { group = "LspSetup", buffer = bufnr })
    local hint_mapping = vim.fn.maparg(" i", "n", false, true)
    assert(hint_mapping.desc == "Toggle inlay hints")
    hint_mapping.callback()
    assert(hints[1] == true, "shared hint toggle must enable Rust hints")
    hint_mapping.callback()
    assert(hints[2] == false, "shared hint toggle must disable Rust hints")

    local commands = {}
    vim.api.nvim_create_user_command("RustLsp", function(opts)
        commands[#commands + 1] = { command = opts.args, bang = opts.bang }
    end, { nargs = "+", bang = true })
    for _, case in ipairs({
        { lhs = " cr", command = "runnables", bang = false },
        { lhs = " cR", command = "runnables", bang = true },
        { lhs = " ct", command = "testables", bang = false },
        { lhs = " cT", command = "testables", bang = true },
        { lhs = " cm", command = "expandMacro", bang = false },
    }) do
        local mapping = vim.fn.maparg(case.lhs, "n", false, true)
        assert(mapping.buffer == 1 and mapping.desc ~= nil)
        mapping.callback()
        assert(vim.deep_equal(commands[#commands], { command = case.command, bang = case.bang }))
    end
end

local ok, failure = xpcall(check, debug.traceback)
vim.lsp.config, vim.lsp.enable = lsp_config, lsp_enable
package.loaded["blink.cmp"] = nil
assert(ok, failure)
print("PASS: stable completion, single Rust LSP owner, Rust commands and native hints")
vim.cmd("qa!")
