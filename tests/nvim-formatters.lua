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
end, debug.traceback)
vim.fn.delete(project, "rf")
assert(ok, err)
print("PASS: nested projects do not borrow a parent formatter")
