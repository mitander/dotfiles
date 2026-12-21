-- Ask real Git and stop at the picker. A work tree need not contain its own .git.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local spec = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/fzf.lua")
local pick
for _, key in ipairs(spec.keys) do
    if key[1] == "<c-p>" then
        pick = key[2]
    end
end

local dir = vim.fn.tempname()
local ok, err = xpcall(function()
    vim.fn.mkdir(dir .. "/work tree/src", "p")
    dir = assert(vim.uv.fs_realpath(dir))
    local function expect_root(expected)
        local selected
        package.loaded["fzf-lua"] = {
            files = function(opts)
                selected = opts.cwd
            end,
        }
        pick()
        assert(vim.wait(2000, function()
            return selected ~= nil
        end))
        assert(selected == expected, vim.inspect(selected))
    end
    vim.env.GIT_DIR, vim.env.GIT_WORK_TREE = nil, nil
    vim.env.GIT_CEILING_DIRECTORIES = dir
    vim.api.nvim_set_current_dir(dir .. "/work tree/src")
    expect_root(vim.fn.getcwd())
    assert(vim.system({ "git", "init", "-q", dir .. "/work tree" }):wait().code == 0)
    expect_root(dir .. "/work tree")
    vim.env.GIT_DIR, vim.env.GIT_WORK_TREE = dir .. "/work tree/.git", dir
    expect_root(dir)
end, debug.traceback)
vim.api.nvim_set_current_dir(root)
vim.fn.delete(dir, "rf")
assert(ok, err)
print("PASS: Git picker roots")

-- A foreign file can change cwd. Only the shell popup should follow it, not Myran roles.
local original_tmux, original_rtp = vim.env.TMUX, vim.o.runtimepath
local system, executable, notify = vim.system, vim.fn.executable, vim.notify
local commands, errors = {}, {}
local standalone = 0
vim.api.nvim_create_user_command("LazyGit", function()
    standalone = standalone + 1
end, {})
ok, err = xpcall(function()
    vim.opt.rtp:prepend(root .. "/nvim/.config/nvim")
    local keys = {}
    for _, plugin in ipairs({ "tmux", "lazygit" }) do
        for _, key in ipairs(require("mitander.plugins." .. plugin).keys) do
            keys[key[1]] = key[2]
        end
    end

    vim.env.TMUX = "fixture"
    vim.fn.executable = function()
        return 1
    end
    vim.notify = function(message, level)
        table.insert(errors, { message, level })
    end
    vim.system = function(command, _, callback)
        table.insert(commands, command)
        callback(command[4] == "git" and { code = 1, stderr = "role failed" } or { code = 0 })
    end

    keys["<leader>Ts"]()
    keys["<leader>TA"]()
    keys["<leader>gg"]()
    assert(vim.wait(1000, function()
        return #errors > 0
    end))
    assert(vim.deep_equal(errors, { { "role failed", vim.log.levels.ERROR } }), vim.inspect(errors))
    assert(standalone == 0, "failed role retried outside Myran")
    keys["<leader>Tp"]()
    vim.env.TMUX = nil
    keys["<leader>gg"]()
    assert(standalone == 1)
    local expected = {
        { "myran", "role", "open", "term" },
        { "myran", "role", "split", "agent" },
        { "myran", "role", "open", "git" },
        { "tmux", "display-popup", "-E", "-d", vim.fn.getcwd(), "-w", "90%", "-h", "80%" },
    }
    assert(vim.deep_equal(commands, expected), vim.inspect(commands))
end, debug.traceback)
vim.system, vim.fn.executable, vim.notify = system, executable, notify
vim.env.TMUX, vim.o.runtimepath = original_tmux, original_rtp
vim.api.nvim_del_user_command("LazyGit")
assert(ok, err)
print("PASS: Workspace role targeting, popup cwd and standalone LazyGit")

-- Run the real BufEnter handler without bootstrapping plugins or touching the host pane.
local data, pane, screenshot =
    vim.env.XDG_DATA_HOME, vim.env.TMUX_PANE, vim.env.NVIM_SCREENSHOT_MODE
dir = vim.fn.tempname()
ok, err = xpcall(function()
    vim.fn.mkdir(dir .. "/plain", "p")
    dir = assert(vim.uv.fs_realpath(dir))
    vim.env.XDG_DATA_HOME, vim.env.TMUX_PANE, vim.env.NVIM_SCREENSHOT_MODE = dir, nil, nil
    local lazy = vim.fn.stdpath("data") .. "/lazy/lazy.nvim/lua/lazy"
    assert(vim.startswith(lazy, dir .. "/"))
    vim.fn.mkdir(lazy, "p")
    assert(vim.fn.writefile({ "return { setup = function() end }" }, lazy .. "/init.lua") == 0)
    vim.opt.rtp:prepend(root .. "/nvim/.config/nvim")
    dofile(root .. "/nvim/.config/nvim/init.lua")
    vim.o.undofile = false

    -- A headless run never claims the pane's navigation keys.
    local system, claims = vim.fn.system, 0
    vim.env.TMUX_PANE = "%0"
    vim.fn.system = function()
        claims = claims + 1
    end
    vim.api.nvim_exec_autocmds("VimEnter", { group = "mitander" })
    vim.fn.system, vim.env.TMUX_PANE = system, nil
    assert(claims == 0, "headless Neovim claimed tmux navigation")

    -- Enter can arrive before Blink installs its command-line mapping.
    local opened = false
    vim.api.nvim_create_user_command("Messages", function()
        opened = true
    end, {})
    vim.api.nvim_feedkeys(vim.keycode(":mes<CR>"), "xt", false)
    vim.api.nvim_del_user_command("Messages")
    assert(opened, "cold :mes skipped the Messages alias")

    -- Only the word replacement shortcut defaults to every match on the line.
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "word word", "word word" })
    vim.api.nvim_feedkeys(vim.keycode(" rwNew<CR>"), "xt", false)
    assert(vim.api.nvim_get_current_line() == "wordNew wordNew", "lost the global replacement")
    vim.cmd("2s/word/other/")
    assert(vim.api.nvim_get_current_line() == "other word", "plain :s replaced more than one match")

    -- An oversized split must not crowd out local words or contribute its own matches.
    vim.cmd.vnew()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "otherWord", string.rep("x", 110000) })
    vim.cmd.wincmd("p")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "localWord localWord" })
    local words = require("mitander.completion").words(0, "Wrd")
    assert(vim.deep_equal(words, { "localWord" }), vim.inspect(words))
    vim.api.nvim_feedkeys(vim.keycode("oloc<C-Space><Tab><Esc>"), "xt", false)
    assert(vim.api.nvim_get_current_line() == "localWord", "Tab lost the local completion")
    vim.bo.modified = false
    vim.cmd.wincmd("p")
    vim.cmd.bwipeout({ bang = true })

    local plain = dir .. "/plain"
    vim.fn.writefile({}, plain .. "/a.txt")
    vim.cmd.edit(plain .. "/a.txt")
    local file = vim.api.nvim_get_current_buf()

    vim.fn.writefile({}, dir .. "/Makefile")
    vim.cmd.edit(dir .. "/Makefile")
    assert(vim.fn.getcwd() == dir)
    vim.fn.mkdir(plain .. "/.git")
    vim.api.nvim_set_current_buf(file)
    assert(vim.fn.getcwd() == plain, "ignored new repository after a root miss")

    vim.cmd.edit(dir .. "/Makefile")
    vim.fn.delete(plain .. "/.git", "d")
    vim.api.nvim_set_current_buf(file)
    assert(vim.fn.getcwd() == dir, "kept removed repository instead of parent Makefile")

    -- Enter can jump across tabs. Close the original list, not the destination window.
    vim.opt.rtp:append(root .. "/nvim/.config/nvim/after")
    vim.cmd("filetype plugin on")
    local target = vim.api.nvim_get_current_win()
    vim.cmd.tabnew()
    local source = vim.api.nvim_get_current_win()
    local entries = { { bufnr = file, lnum = 1, text = "result" } }
    for _, kind in ipairs({ "quickfix", "location" }) do
        vim.api.nvim_set_current_win(source)
        if kind == "quickfix" then
            vim.fn.setqflist(entries)
            vim.cmd.copen()
        else
            vim.fn.setloclist(0, entries)
            vim.cmd.lopen()
        end
        local list = vim.api.nvim_get_current_win()
        vim.api.nvim_feedkeys(vim.keycode("<CR>"), "xt", false)
        assert(not vim.api.nvim_win_is_valid(list), kind .. " list did not close")
        assert(vim.api.nvim_get_current_win() == target, kind .. " lost the open tab")
    end
end, debug.traceback)
if vim.fn.exists("#mitander") == 1 then
    vim.api.nvim_clear_autocmds({ group = "mitander", event = "VimLeavePre" })
end
vim.env.XDG_DATA_HOME, vim.env.TMUX_PANE, vim.env.NVIM_SCREENSHOT_MODE = data, pane, screenshot
vim.api.nvim_set_current_dir(root)
vim.fn.delete(dir, "rf")
assert(ok, err)
print("PASS: cold aliases, completion beside a large split, root changes and cross-tab list jumps")
