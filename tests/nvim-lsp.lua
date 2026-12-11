-- An upstream on_dir(nil) still starts oxlint. Don't attach it to unrelated projects.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local spec = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/lsp.lua")
vim.lsp.config.oxlint = {
    root_dir = function(_, on_dir)
        on_dir(nil)
    end,
    before_init = function(_, config)
        config.initialized = true
    end,
}
vim.lsp.config.biome = {
    root_dir = function(bufnr, on_dir)
        on_dir(vim.fs.root(bufnr, { "biome.json" }))
    end,
}
vim.lsp.enable = function() end
spec.config(nil, spec.opts)
local oxlint = vim.lsp.config.oxlint
local dir = vim.fn.tempname()
local ok, err = xpcall(function()
    vim.fn.mkdir(dir .. "/src", "p")
    dir = assert(vim.uv.fs_realpath(dir))
    local buf = vim.fn.bufadd(dir .. "/src/a.ts")
    oxlint.root_dir(buf, function()
        error("oxlint started without a project config")
    end)

    vim.fn.writefile({}, dir .. "/oxlint.config.js")
    local config = {}
    oxlint.root_dir(buf, function(path)
        config.root_dir = path
    end)
    assert(config.root_dir == dir)
    oxlint.before_init({}, config)
    assert(config.settings.configPath == "oxlint.config.js" and config.initialized)
end, debug.traceback)
vim.fn.delete(dir, "rf")
assert(ok, err)
print("PASS: oxlint project detection and upstream initialization")

-- Biome starts only once the repository's pinned binary is installed.
local biome = vim.lsp.config.biome
dir = vim.fn.tempname()
ok, err = xpcall(function()
    vim.fn.mkdir(dir .. "/src", "p")
    vim.fn.writefile({ "{}" }, dir .. "/biome.json")
    dir = assert(vim.uv.fs_realpath(dir))
    local buf = vim.fn.bufadd(dir .. "/src/a.tsx")
    biome.root_dir(buf, function()
        error("Biome started before `pnpm install`")
    end)

    local biome_bin = dir .. "/node_modules/.bin/biome"
    vim.fn.mkdir(vim.fs.dirname(biome_bin), "p")
    vim.fn.writefile({ "#!/bin/sh" }, biome_bin)
    vim.fn.setfperm(biome_bin, "rwxr-xr-x")
    local found
    biome.root_dir(buf, function(path)
        found = path
    end)
    assert(found == dir)
end, debug.traceback)
vim.fn.delete(dir, "rf")
assert(ok, err)

assert(vim.tbl_contains(spec.ft, "cs"), "C# must trigger LSP loading")
local roslyn = vim.lsp.config.roslyn_ls
local analysis = roslyn.settings["csharp|background_analysis"]
assert(
    analysis.dotnet_analyzer_diagnostics_scope == "openFiles"
        and analysis.dotnet_compiler_diagnostics_scope == "openFiles",
    "Roslyn must not analyze the whole solution in the background"
)
assert(roslyn.cmd_env.DOTNET_gcServer == "0", "Roslyn must use the workstation GC")
print("PASS: Biome waits for its pinned binary and Roslyn diagnoses open files")

local buf = vim.api.nvim_get_current_buf()
vim.api.nvim_exec_autocmds("LspAttach", { group = "LspSetup", buf = buf })
assert(vim.fn.maparg("gd", "n", false, true).buffer == 1, "LSP mappings were not attached")
assert(
    vim.fn.maparg("<leader>d", "n", false, true).buffer ~= 1,
    "LSP shadowed the diagnostics picker"
)
assert(vim.fn.maparg("<C-s>", "i", false, true).buffer == 0, "LSP shadowed native signature help")

vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "start", "one", "two", "three" })
local ns = vim.api.nvim_create_namespace("test-diagnostics")
vim.diagnostic.set(ns, buf, {
    { lnum = 1, col = 0, message = "first" },
    { lnum = 2, col = 0, message = "second" },
    { lnum = 3, col = 0, message = "third" },
})
vim.api.nvim_feedkeys("3]d", "xt", false)
assert(vim.fn.line(".") == 4, "forward diagnostic count ignored")
vim.api.nvim_feedkeys("2[d", "xt", false)
assert(vim.fn.line(".") == 2, "backward diagnostic count ignored")
print("PASS: native signature help and counted diagnostic jumps after LSP attachment")

-- A second, unsaved manifest needs the plugin's read hook, not just its keymaps.
local cargo = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/crates.lua")
local previous = package.loaded.crates
local crates = {
    show_versions_popup = function() end,
    show_features_popup = function() end,
    show_dependencies_popup = function() end,
    update_crate = function() end,
    upgrade_crate = function() end,
    update_crates = function() end,
    upgrade_crates = function() end,
}
package.loaded.crates = crates
ok, err = xpcall(function()
    cargo.init()
    vim.api.nvim_create_autocmd("BufReadPost", {
        group = vim.api.nvim_create_augroup("Crates", {}),
        pattern = "Cargo.toml",
        callback = function(event)
            cargo.opts.on_attach(event.buf)
        end,
    })
    vim.cmd.edit({ args = { vim.fn.tempname() .. "/Cargo.toml" }, bang = true })
    local function mapping(key, mode)
        return vim.fn.maparg("<leader>c" .. key, mode or "n", false, true).callback
    end
    assert(mapping("u") == crates.update_crate and mapping("U") == crates.upgrade_crate)
    assert(mapping("u", "x") == crates.update_crates and mapping("U", "x") == crates.upgrade_crates)
    assert(mapping("f") == crates.show_features_popup)
    assert(mapping("d") == crates.show_dependencies_popup)
    assert(not mapping("a"), "Cargo claimed the code action shortcut")
    vim.api.nvim_exec_autocmds("LspAttach", { group = "LspSetup", buf = 0 })
    assert(mapping("a") == vim.lsp.buf.code_action and mapping("v") == crates.show_versions_popup)
end, debug.traceback)
package.loaded.crates = previous
assert(ok, err)
print("PASS: new Cargo manifests attach without overriding code actions")
