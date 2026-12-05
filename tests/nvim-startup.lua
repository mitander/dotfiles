-- Run with: nvim --clean --headless -l tests/nvim-startup.lua
-- Requires installed plugins/parsers. No language servers, downloads or live sessions are started.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local config = root .. "/nvim/.config/nvim"
local data = vim.fn.stdpath("data")
local plugins = vim.env.NVIM_LAZY_DIR or data .. "/lazy"
local temporary = vim.fn.tempname()

local function check()
    assert(vim.fn.isdirectory(plugins .. "/lazy.nvim") == 1, "install plugins separately first")
    vim.fn.mkdir(temporary .. "/config", "p")
    vim.fn.mkdir(temporary .. "/data/nvim", "p")
    vim.fn.mkdir(temporary .. "/files/dprint/.config", "p")
    vim.fn.writefile({}, temporary .. "/files/.marksman.toml")
    assert(vim.uv.fs_symlink(config, temporary .. "/config/nvim"))
    assert(vim.uv.fs_symlink(plugins, temporary .. "/data/nvim/lazy"))
    assert(vim.uv.fs_symlink(data .. "/site", temporary .. "/data/nvim/site"))

    local env = vim.fn.environ()
    for _, name in ipairs({ "TMUX", "TMUX_PANE", "NVIM", "NVIM_APPNAME", "NVIM_LOG_FILE" }) do
        env[name] = nil
    end
    env.XDG_CONFIG_HOME = temporary .. "/config"
    env.XDG_DATA_HOME = temporary .. "/data"
    env.XDG_STATE_HOME = temporary .. "/state"
    env.XDG_CACHE_HOME = temporary .. "/cache"
    env.FLUME_DATA_DIR = temporary .. "/flume"
    env.DOTFILES_DIR = root
    env.TEST_EXPECTED_PATH = env.PATH

    local driver = temporary .. "/driver.lua"
    vim.fn.writefile(
        vim.split(
            [[
local started = vim.uv.hrtime()
local starts = {}
vim.lsp.start = function(server)
    starts[#starts + 1] = {
        name = server.name,
        snippets = server.capabilities.textDocument.completion.completionItem.snippetSupport,
    }
end
local lazy_path = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
vim.opt.rtp:prepend(lazy_path)
local lazy = require('lazy')
local setup = lazy.setup
lazy.setup = function(opts)
    opts.install.missing = false
    opts.spec = {
        { import = opts.spec },
        { 'saghen/blink.cmp', opts = { fuzzy = { implementation = 'lua', prebuilt_binaries = { download = false } } } },
    }
    return setup(opts)
end
vim.api.nvim_create_autocmd('VimEnter', {
    once = true,
    callback = function()
        local entered_ms = (vim.uv.hrtime() - started) / 1e6
        vim.api.nvim_exec_autocmds('UIEnter', {})
        vim.defer_fn(function()
            local ok, result = xpcall(function()
                if vim.env.TEST_EXPECT_LSP == '1' then
                    assert(vim.wait(5000, function() return #starts > 0 end), 'first supported file did not activate LSP')
                    assert(vim.wait(5000, function()
                        local trigger = package.loaded['blink.cmp.completion.trigger']
                        return trigger and trigger.cmdline_events ~= nil
                    end), 'completion event handlers did not initialize')
                end
                assert(vim.env.PATH == vim.env.TEST_EXPECTED_PATH, 'editor startup must not override tool PATH')
                assert(not require('lazy.core.config').plugins['mason.nvim'], 'Mason must not be registered')
                assert(not package.loaded.outline, 'Outline must stay unloaded until requested')
                local outline_spec = dofile(vim.env.DOTFILES_DIR .. '/nvim/.config/nvim/lua/mitander/plugins/outline.lua')
                for _, command in ipairs(outline_spec.cmd) do
                    assert(vim.fn.exists(':' .. command) == 2, 'Outline command lost: ' .. command)
                end
                local _, icon_color = require('nvim-web-devicons').get_icon_color('sample.go', 'go')
                assert(
                    icon_color == require('flume').colors.icon_cyan,
                    'real startup must apply the themed icon provider configuration'
                )
                local result = {
                    entered_ms = entered_ms,
                    blink_loaded = package.loaded['blink.cmp'] ~= nil,
                    treesitter_active = vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil,
                    starts = starts,
                    generic_rust_enabled = vim.lsp.is_enabled('rust_analyzer'),
                }
                if vim.bo.filetype == 'lua' and not require('mitander.buffer_limits').is_large(0) then
                    local spec = dofile(vim.env.DOTFILES_DIR .. '/nvim/.config/nvim/lua/mitander/plugins/blink.lua')
                    local provider = spec.opts.sources.providers.buffer
                    local source = require('blink.cmp.sources.buffer').new(provider.opts)
                    vim.cmd.vsplit()
                    local large = vim.api.nvim_create_buf(true, false)
                    vim.api.nvim_win_set_buf(0, large)
                    vim.api.nvim_buf_set_lines(large, 0, -1, false, { string.rep('z', 10000000) })
                    vim.cmd.wincmd('p')
                    local read_lines = vim.api.nvim_buf_get_lines
                    vim.api.nvim_buf_get_lines = function(buffer, ...)
                        assert(buffer ~= large, 'completion copied a large visible buffer')
                        return read_lines(buffer, ...)
                    end
                    local done = false
                    local completion_started = vim.uv.hrtime()
                    source:get_completions({}, function(response)
                        result.completion_ms = (vim.uv.hrtime() - completion_started) / 1e6
                        result.completion_items = #response.items
                        done = true
                    end)
                    assert(vim.wait(2000, function() return done end), 'completion timed out')
                    vim.api.nvim_buf_get_lines = read_lines
                end
                if vim.bo.filetype == 'markdown' then
                    local source = vim.api.nvim_get_current_win()
                    if vim.fn.expand('%:t') == 'small.md' then
                        vim.cmd.normal(' o')
                    else
                        vim.cmd.OutlineOpen()
                    end
                    assert(vim.wait(3000, function() return vim.bo.filetype == 'Outline' end), 'Outline did not open')
                    vim.cmd.OutlineClose()
                    assert(vim.api.nvim_get_current_win() == source, 'Outline close lost the editing window')
                end
                return result
            end, debug.traceback)
            local function finish(success, response)
                vim.fn.writefile({ vim.json.encode(success and response or { error = response }) }, vim.env.TEST_RESULT)
                vim.cmd('qa!')
            end
            if ok and vim.fn.expand('%:t') == 'large.lua' then
                vim.api.nvim_input(':e dprint/')
                local deadline = vim.uv.hrtime() + 5e9
                local function check_hidden()
                    local items = require('blink.cmp').get_items()
                    if (#items ~= 1 or items[1].label ~= '.config/') and vim.uv.hrtime() < deadline then
                        vim.defer_fn(check_hidden, 10)
                        return
                    end
                    if #items ~= 1 or items[1].label ~= '.config/' then
                        finish(false, 'expected only .config/ after :e dprint/: ' .. vim.inspect(items))
                        return
                    end
                    vim.api.nvim_input('<Tab>')
                    local function check_inserted()
                        local line = vim.fn.getcmdline()
                        if line ~= 'e dprint/.config/' and vim.uv.hrtime() < deadline then
                            vim.defer_fn(check_inserted, 10)
                            return
                        end
                        finish(line == 'e dprint/.config/', line == 'e dprint/.config/' and result or line)
                    end
                    vim.defer_fn(check_inserted, 10)
                end
                vim.defer_fn(check_hidden, 10)
            elseif ok and vim.fn.expand('%:t') == 'small.lua' then
                vim.v.errmsg = ''
                vim.api.nvim_input(':mes')
                local deadline = vim.uv.hrtime() + 5e9
                local function check_cmdline()
                    if #require('blink.cmp').get_items() == 0 and vim.uv.hrtime() < deadline then
                        vim.defer_fn(check_cmdline, 10)
                        return
                    end
                    local completed, response = xpcall(function()
                        assert(vim.fn.getcmdline() == 'mes', 'command-line input was not processed')
                        assert(vim.v.errmsg == '', vim.v.errmsg)
                        local items = require('blink.cmp').get_items()
                        assert(#items > 0, 'command-line completion must return real suggestions: ' .. vim.inspect(require('blink.cmp').get_context()))
                        result.cmdline_items = #items
                        return result
                    end, debug.traceback)
                    finish(completed, response)
                end
                vim.defer_fn(check_cmdline, 10)
            else
                finish(ok, result)
            end
        end, 100)
    end,
})
]],
            "\n"
        ),
        driver
    )

    for _, case in ipairs({
        { name = "plain.txt", text = "plain text", lsp = false, treesitter = false },
        { name = "small.md", text = "# Heading\n\nSome text", lsp = true, treesitter = true },
        {
            name = "large.md",
            text = string.rep("# Heading\n\nSome text\n", 6000),
            lsp = true,
            treesitter = false,
        },
        {
            name = "small.lua",
            text = "local alpha = 42\nreturn alpha",
            lsp = true,
            treesitter = true,
        },
        {
            name = "large.lua",
            text = string.rep("local alpha = 42\n", 7000),
            lsp = true,
            treesitter = false,
        },
        { name = "small.rs", text = "fn main() {}", lsp = true, treesitter = true },
        { name = "small.ts", text = "const answer: number = 42;", lsp = true, treesitter = true },
    }) do
        local file = temporary .. "/files/" .. case.name
        vim.fn.writefile(vim.split(case.text, "\n"), file)
        env.TEST_RESULT = temporary .. "/" .. case.name .. ".json"
        env.TEST_EXPECT_LSP = case.lsp and "1" or "0"
        local process = vim.system({
            vim.v.progpath,
            "--headless",
            "-i",
            "NONE",
            "-n",
            "--cmd",
            "lua dofile(" .. vim.inspect(driver) .. ")",
            file,
        }, { env = env, clear_env = true, cwd = temporary .. "/files", text = true }):wait(
            20000
        )
        assert(process.code == 0, case.name .. ": " .. vim.inspect(process))
        local result = vim.json.decode(table.concat(vim.fn.readfile(env.TEST_RESULT), "\n"))
        assert(not result.error, (result.error or "") .. "\n" .. (process.stderr or ""))
        assert(result.blink_loaded == case.lsp, case.name .. ": completion load")
        assert(result.treesitter_active == case.treesitter, case.name .. ": Treesitter cutoff")
        if case.lsp then
            assert(#result.starts > 0, case.name .. ": first supported file did not activate LSP")
            for _, start in ipairs(result.starts) do
                assert(start.snippets, case.name .. ": completion capabilities lost")
                if case.name:match("%.md$") then
                    assert(start.name == "marksman", "Marksman must own Markdown startup")
                end
            end
            if case.name == "small.rs" then
                assert(
                    not result.generic_rust_enabled,
                    "generic Rust LSP startup must stay disabled"
                )
                for _, start in ipairs(result.starts) do
                    assert(start.name == "rust-analyzer", "Rustaceanvim must own Rust startup")
                end
            end
        else
            assert(#result.starts == 0, case.name .. ": unrelated file activated LSP")
        end
        if result.completion_items then
            assert(result.completion_items > 0, "large split suppressed small-buffer completion")
        end
        print(case.name .. ": " .. vim.json.encode(result))
    end
end

local ok, failure = xpcall(check, debug.traceback)
vim.fn.delete(temporary, "rf")
assert(ok, failure)
print("PASS: installed startup, filetype activation, Treesitter cutoff and completion isolation")
vim.cmd("qa!")
