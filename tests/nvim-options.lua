-- Run with: nvim --clean --headless -l tests/nvim-options.lua [nvim-bqf directory]
-- Load the real init with a no-op plugin manager in an isolated data directory.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local config = root .. "/nvim/.config/nvim"
local temporary = vim.fn.tempname()

local function type_keys(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local function check()
    vim.fn.mkdir(temporary, "p")
    temporary = assert(vim.uv.fs_realpath(temporary))
    vim.env.XDG_DATA_HOME = temporary .. "/data"
    vim.env.TMUX, vim.env.TMUX_PANE = nil, nil
    local lazy = vim.fn.stdpath("data") .. "/lazy/lazy.nvim/lua/lazy"
    vim.fn.mkdir(lazy, "p")
    vim.fn.writefile({ "return { setup = function() end }" }, lazy .. "/init.lua")
    vim.opt.rtp:prepend(config)
    vim.opt.rtp:append(config .. "/after")
    local bqf = dofile(config .. "/lua/mitander/plugins/bqf.lua")
    assert(bqf.opts.func_map.open == "" and bqf.opts.func_map.openc == "<CR>")
    if arg[1] then
        vim.opt.rtp:prepend(arg[1])
        vim.opt.rtp:append(arg[1] .. "/after")
        require("bqf").setup(bqf.opts)
    end
    dofile(config .. "/init.lua")
    vim.cmd("filetype plugin indent on")

    -- Typos in command names are corrected, never inserted text or command arguments.
    type_keys("iW Q Wq wQ WQ <Esc>")
    assert(
        vim.api.nvim_get_current_line() == "W Q Wq wQ WQ ",
        "command typos rewrote inserted text"
    )
    type_keys(":let g:literal = 'W Q Wq wQ WQ '<CR>")
    assert(vim.g.literal == "W Q Wq wQ WQ ", "abbreviations rewrote command arguments")
    for typed, command in pairs({ W = "w", Q = "q", Wq = "wq", wQ = "wq", WQ = "wq" }) do
        -- Expand without executing a write or quit. Capture the result before cancellation.
        local observed
        vim.keymap.set("c", "<F12>", function()
            observed = vim.fn.getcmdline()
            return "<C-c>"
        end, { expr = true })
        type_keys(":" .. typed .. " <F12>")
        assert(observed == command .. " ", "lost command abbreviation: " .. typed)
    end
    vim.bo.modified = false

    -- Both list types select the result and close only their own list window.
    local file = temporary .. "/result.txt"
    vim.fn.writefile({ "first", "second" }, file)
    local entries = { { filename = file, lnum = 2, text = "result" } }
    for _, kind in ipairs({ "quickfix", "location" }) do
        if kind == "quickfix" then
            vim.fn.setqflist(entries)
            vim.cmd.copen()
        else
            vim.fn.setloclist(0, entries)
            vim.cmd.lopen()
        end
        local list_window = vim.api.nvim_get_current_win()
        assert(vim.fn.maparg("q", "n", false, true).buffer == 1)
        type_keys(arg[1] and "<CR>" or "q")
        assert(not vim.api.nvim_win_is_valid(list_window), kind .. " list did not close")
        if arg[1] then
            assert(vim.fn.expand("%:p") == file and vim.fn.line(".") == 2, "lost selected result")
        end
    end

    vim.cmd.copen()
    vim.bo.filetype = "text"
    assert(
        vim.fn.maparg("q", "n", false, true).buffer == 0,
        "quickfix key leaked after filetype change"
    )
    assert(vim.fn.maparg("<Esc>", "n") == "", "quickfix Escape leaked after filetype change")
    vim.cmd.cclose()
end

local ok, failure = xpcall(check, debug.traceback)
vim.fn.delete(temporary, "rf")
assert(ok, failure)
print("PASS: command-only abbreviations and native quickfix/location-list filetype lifecycle")
vim.cmd("qa!")
