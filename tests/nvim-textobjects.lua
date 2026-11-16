-- Run with: nvim --clean --headless -l tests/nvim-textobjects.lua [plugin directory]
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local config = root .. "/nvim/.config/nvim"
vim.opt.rtp:prepend(config)
local spec = dofile(config .. "/lua/mitander/plugins/treesitter.lua")
assert(spec.dependencies[1].branch == "main", "textobjects must use the matching API branch")

if arg[1] then
    vim.opt.rtp:prepend(arg[1] .. "/nvim-treesitter")
    vim.opt.rtp:prepend(arg[1] .. "/nvim-treesitter-textobjects")
else
    package.loaded["nvim-treesitter"] = { setup = function() end }
    package.loaded["nvim-treesitter-textobjects"] = {
        setup = function(opts)
            assert(opts.select.lookahead and opts.move.set_jumps)
            assert(
                opts.select.keymaps == nil and opts.move.enable == nil,
                "remove obsolete options"
            )
        end,
    }
end
spec.config()

local function mapping(mode, key)
    local map = vim.fn.maparg(key, mode, false, true)
    assert(type(map.callback) == "function", "missing textobject mapping: " .. mode .. " " .. key)
    return map.callback
end

-- Each mapping must invoke the pinned API with its own capture and query group.
local select_module = "nvim-treesitter-textobjects.select"
local move_module = "nvim-treesitter-textobjects.move"
local original_select, original_move = package.loaded[select_module], package.loaded[move_module]
local observed
package.loaded[select_module] = {
    select_textobject = function(capture, group)
        observed = { "select", capture, group }
    end,
}
package.loaded[move_module] = setmetatable({}, {
    __index = function(_, method)
        return function(capture, group)
            observed = { method, capture, group }
        end
    end,
})
for key, capture in pairs({
    af = "@function.outer",
    ["if"] = "@function.inner",
    ac = "@class.outer",
    ic = "@class.inner",
    aa = "@parameter.outer",
    ia = "@parameter.inner",
}) do
    for _, mode in ipairs({ "x", "o" }) do
        mapping(mode, key)()
        assert(vim.deep_equal(observed, { "select", capture, "textobjects" }))
    end
end
for _, case in ipairs({
    { "]f", "goto_next_start", "@function.outer" },
    { "]c", "goto_next_start", "@class.outer" },
    { "]F", "goto_next_end", "@function.outer" },
    { "]C", "goto_next_end", "@class.outer" },
    { "[f", "goto_previous_start", "@function.outer" },
    { "[c", "goto_previous_start", "@class.outer" },
    { "[F", "goto_previous_end", "@function.outer" },
    { "[C", "goto_previous_end", "@class.outer" },
}) do
    for _, mode in ipairs({ "n", "x", "o" }) do
        mapping(mode, case[1])()
        assert(vim.deep_equal(observed, { case[2], case[3], "textobjects" }))
    end
end
package.loaded[select_module], package.loaded[move_module] = original_select, original_move

if arg[1] then
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {
        "local value = 1",
        "",
        "function alpha(first, second)",
        "    return first + second",
        "end",
        "",
        "function beta()",
        "    return value",
        "end",
    })
    vim.bo.filetype = "lua"
    vim.treesitter.get_parser(0, "lua"):parse()
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    mapping("n", "]f")()
    assert(vim.fn.line(".") == 3, "next function must reach alpha")
    mapping("n", "]f")()
    assert(vim.fn.line(".") == 7, "next function must reach beta")
    mapping("n", "[f")()
    assert(vim.fn.line(".") == 3, "previous function must reach alpha")
    vim.api.nvim_win_set_cursor(0, { 4, 4 })
    vim.cmd.normal("yaf")
    assert(
        vim.fn.getreg('"') == "function alpha(first, second)\n    return first + second\nend",
        "function selection lost its parser range"
    )
    vim.api.nvim_win_set_cursor(0, { 3, 16 })
    vim.cmd.normal("yia")
    assert(vim.fn.getreg('"') == "first", "parameter selection must use textobjects queries")
end
print("PASS: textobject mappings" .. (arg[1] and " and native parser selections/motions" or ""))
vim.cmd("qa!")
