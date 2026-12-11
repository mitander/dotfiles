-- The closest config owns both the working directory and the pinned formatter.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local spec = dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/conform.lua")
local formatter = spec.opts.formatters.dprint
local project = vim.fn.tempname()
local ok, err = xpcall(function()
    local docs = project .. "/docs"
    local context = { dirname = docs }
    vim.fn.mkdir(docs, "p")
    vim.fn.mkdir(project .. "/.dev-tools/bin", "p")
    local pinned = project .. "/.dev-tools/bin/dprint"
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, pinned)
    vim.fn.setfperm(pinned, "rwxr-xr-x")
    package.loaded["conform.util"] = {
        from_node_modules = function(name)
            return function()
                return "node_modules/.bin/" .. name
            end
        end,
    }

    assert(formatter.cwd(nil, context) == docs)
    vim.fn.writefile({ "{}" }, project .. "/dprint.json")
    assert(formatter.cwd(nil, context) == project)
    assert(formatter.command(nil, context) == pinned)

    vim.fn.writefile({ "{}" }, docs .. "/.dprint.jsonc")
    assert(formatter.cwd(nil, context) == docs)
    assert(formatter.command(nil, context) == "node_modules/.bin/dprint")
    vim.fn.delete(docs .. "/.dprint.jsonc")

    -- A Biome repository never falls back to the dprint defaults, unless a nearer dprint config
    -- claims the directory.
    vim.fn.delete(project .. "/dprint.json")
    assert(formatter.condition(nil, context), "unconfigured projects use the dprint defaults")
    vim.fn.writefile({ "{}" }, project .. "/biome.json")
    assert(not formatter.condition(nil, context), "dprint must not restyle a Biome repository")
    vim.fn.writefile({ "{}" }, docs .. "/dprint.json")
    assert(formatter.condition(nil, context))

    local by_ft = spec.opts.formatters_by_ft
    local biome_first = { "biome", "prettierd", "dprint", stop_after_first = true }
    assert(vim.deep_equal(by_ft.typescriptreact, biome_first))
    assert(by_ft.markdown[1] == "prettierd", "Biome must not receive languages it cannot format")
    assert(spec.opts.formatters.biome.require_cwd, "Biome runs only where it is configured")
    assert(by_ft.cs.lsp_format == "prefer", "C# formats through the LSP and .editorconfig")
end, debug.traceback)
vim.fn.delete(project, "rf")
assert(ok, err)
print("PASS: nested projects and Biome repositories keep their own formatter")
