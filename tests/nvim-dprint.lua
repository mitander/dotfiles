-- Exercise Conform with unsaved edits, a literal path and conflicting project tools.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local project = vim.fn.tempname() .. [[ space & ' " < >]]
local function format(name, filetype, lines, should_fail)
    local file = project .. "/" .. name
    vim.fn.writefile({ "original on disk" }, file)
    vim.cmd.enew({ bang = true })
    vim.api.nvim_buf_set_name(0, file)
    vim.bo.filetype = filetype
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)

    local completed, failure = false, nil
    require("conform").format({ async = false, timeout_ms = 5000 }, function(err)
        completed, failure = true, err
    end)
    assert(completed, "formatter callback did not run")
    assert(vim.deep_equal(vim.fn.readfile(file), { "original on disk" }), "formatter wrote to disk")
    local result = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    if should_fail then
        assert(failure and vim.deep_equal(result, lines), "formatter failure lost unsaved edits")
    else
        assert(not failure, vim.inspect(failure))
        assert(not vim.deep_equal(result, lines), "formatter skipped " .. name)
    end
    return result
end

local ok, failure = xpcall(function()
    vim.env.DPRINT_CONFIG_DIR = root .. "/dprint/.config/dprint"
    vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/lazy/conform.nvim")
    local opts = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/conform.lua").opts
    opts.format_on_save = nil
    opts.notify_on_error = false
    require("conform").setup(opts)

    vim.fn.mkdir(project, "p")
    format("example.json", "json", { '{"x":1}' })

    -- Native formatters must bypass a repository-wide dprint command.
    local bin = project .. "/.dev-tools/bin"
    vim.fn.mkdir(bin, "p")
    vim.fn.writefile({ "{}" }, project .. "/dprint.json")
    vim.fn.writefile({ "#!/bin/sh", "exit 99" }, bin .. "/dprint")
    assert(vim.fn.setfperm(bin .. "/dprint", "rwxr-xr-x") == 1)
    local python = format("example.py", "python", { "import sys", "import os", "x=1" })
    assert(vim.tbl_contains(python, "import os") and vim.tbl_contains(python, "import sys"))

    -- Compare stdin formatting with Cargo on the same unsaved source.
    vim.fn.writefile({
        "[package]",
        'name = "format_fixture"',
        'version = "0.1.0"',
        'edition = "2024"',
        "[lib]",
        'path = "example.rs"',
    }, project .. "/Cargo.toml")
    vim.fn.writefile({ 'edition = "2024"', "max_width = 60" }, project .. "/rustfmt.toml")
    local source = { "pub async fn example(){let values=[1,2,3,4,5,6,7,8,9,10];}" }
    local rust = format("example.rs", "rust", source)
    vim.fn.writefile(source, project .. "/example.rs")
    local cargo = vim.system({ "cargo", "fmt", "--all" }, {
        cwd = project,
        env = { RUSTUP_AUTO_INSTALL = "0" },
        text = true,
    }):wait(10000)
    assert(cargo.code == 0, cargo.stderr)
    assert(vim.deep_equal(vim.fn.readfile(project .. "/example.rs"), rust))

    vim.fn.writefile({ "#!/bin/sh", "printf replacement; exit 1" }, bin .. "/clang-format")
    assert(vim.fn.setfperm(bin .. "/clang-format", "rwxr-xr-x") == 1)
    vim.env.PATH = bin .. ":" .. vim.env.PATH
    format("failure.c", "c", { "int main(){return 0;}" }, true)
end, debug.traceback)
vim.fn.delete(project, "rf")
assert(ok, failure)
print("PASS: buffer-only formatting, project routing and failure preservation")
