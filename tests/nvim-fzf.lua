-- Observe literal search arguments after fzf-lua builds the final shell command.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local plugins = vim.fn.stdpath("data") .. "/lazy"
assert(vim.fn.filereadable(plugins .. "/lazy.nvim/lua/lazy/init.lua") == 1, "install Lazy first")
package.loaded.lazy = { setup = function() end }
vim.opt.runtimepath:prepend(root .. "/nvim/.config/nvim")
vim.env.TMUX, vim.env.TMUX_PANE = nil, nil
vim.opt.runtimepath:prepend(vim.env.FLUME_RUNTIME or (plugins .. "/flume.nvim"))
dofile(root .. "/nvim/.config/nvim/init.lua")
vim.opt.runtimepath:append(plugins .. "/fzf-lua")
local spec = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/fzf.lua")
spec.config(nil, spec.opts)
local picker = require("fzf-lua.make_entry")
local config = require("fzf-lua.config")
local directory = vim.fn.tempname()

local ok, failure = xpcall(function()
    vim.fn.mkdir(directory, "p")
    vim.fn.writefile({ "error" }, directory .. "/keep.rs")
    local marker = directory .. "/must-not-exist"
    for _, case in ipairs({
        { query = "$(touch " .. marker .. ") -- *.rs", code = 1 },
        { query = "error -- *.rs !$(touch${IFS}" .. marker .. ")", code = 0 },
    }) do
        local command = picker.get_grep_cmd(vim.deepcopy(config.globals.grep), case.query, true)
        local result = vim.system({ "/bin/sh", "-c", command }, { cwd = directory }):wait()
        assert(result.code == case.code and result.stderr == "", vim.inspect(result))
        assert(vim.fn.filereadable(marker) == 0, "search input was executed by the shell")
    end

    local _, flags = picker.glob_parse("error -- a'b\\c", config.globals.grep)
    local result = vim.system({ "/bin/sh", "-c", "printf '%s\\0' " .. flags }):wait()
    assert(result.code == 0 and result.stdout == "--glob\0a'b\\c\0", vim.inspect(result))

    -- File pickers pin the filename and start without a preview. Search keeps its preview.
    for _, name in ipairs({ "files", "git.files" }) do
        local opts = config.normalize_opts({}, name)
        assert(opts.winopts.preview.hidden, name .. " preview must start hidden")
        assert(opts.fzf_opts["--freeze-left"] == 1, name .. " must pin the filename")
        assert(opts.fzf_opts["--delimiter"] == "[\t]", name .. " must split at the filename")
    end
    assert(not config.normalize_opts({}, "grep").winopts.preview.hidden)

    -- Decode real picker entries but stop before launching Finder.
    if vim.fn.has("macunix") == 1 then
        local files = config.normalize_opts({}, "files")
        local names = { "image with spaces.png", "quote'$(literal).jpg" }
        local reveal = files.actions["ctrl-o"].fn
        local system, request = vim.system, nil
        vim.system = function(command)
            request = command
        end
        local revealed, err = pcall(reveal, names, { cwd = directory })
        vim.system = system
        assert(revealed, err)
        local expected =
            { "open", "-R", directory .. "/" .. names[1], directory .. "/" .. names[2] }
        assert(vim.deep_equal(request, expected), vim.inspect(request))
    end
end, debug.traceback)
vim.fn.delete(directory, "rf")
assert(ok, failure)
print("PASS: literal fzf-lua search and file arguments")
