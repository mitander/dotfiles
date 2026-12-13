-- Each case can quit Neovim. For the others, a clean exit alone would hide lost work.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local function check(scenario, should_exit)
    local result = vim.system({
        vim.v.progpath,
        "--clean",
        "--headless",
        "-l",
        root .. "/tests/nvim-files-quit.lua",
        root,
        arg[1],
        arg[2],
        scenario,
    }, { text = true }):wait(10000)
    local output = result.stdout .. result.stderr
    assert(result.code == 0, scenario .. ": " .. output)
    local survived = output:find("SURVIVED: " .. scenario, 1, true) ~= nil
    assert(survived == not should_exit, "unexpected editor lifetime: " .. scenario)
end

check("tree-exit", true)
check("outline-exit", true)
check("tree-float", true)
check("tree-tab")
check("tree-background-tab")
check("tree-hidden-dirty")
check("outline-tab")
check("outline-hidden-dirty")
check("outline-split")
check("outline-stale")
check("oil-standalone")
print("PASS: sidebar cleanup, tab targeting and hidden edits")
