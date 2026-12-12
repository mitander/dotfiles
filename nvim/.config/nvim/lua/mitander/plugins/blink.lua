local quiet_commands = {
    q = true,
    qa = true,
    qall = true,
    quit = true,
    w = true,
    wa = true,
    wall = true,
    write = true,
    wq = true,
    wqa = true,
    wqall = true,
    x = true,
    xa = true,
    xall = true,
    exit = true,
    xit = true,
}

local function show_menu(ctx)
    local line = vim.trim(ctx.line or "")
    local command = line:match("^([%a]+)!?$")
    return vim.fn.getcmdtype() == ":"
        and line ~= ""
        and not (command and quiet_commands[command:lower()])
end

local path_completion = { file = true, dir = true, file_in_path = true, dir_in_path = true }

-- Native wildtrigger() omits dotfiles after a slash. Ask Ex for them too, respecting wildignore.
local function complete_cmdline(source, ctx, callback)
    local line = ctx.line
    if
        vim.fn.getcmdtype() ~= ":"
        or ctx.cursor[2] ~= #line
        or line:sub(-1) ~= "/"
        or not path_completion[vim.fn.getcompletiontype(line)]
    then
        return source:get_completions(ctx, callback)
    end

    local hidden = vim.fn.getcompletion(line .. ".", "cmdline", true)
    return source:get_completions(ctx, function(result)
        for _, path in ipairs(hidden) do
            local name = path:match("([^/]+/?)$")
            if name and name:sub(1, 1) == "." and name ~= "./" and name ~= "../" then
                table.insert(result.items, { label = name, insertText = vim.fn.fnameescape(name) })
            end
        end
        callback(result)
    end)
end

return {
    "saghen/blink.cmp",
    -- Blink schedules setup, so CmdlineEnter would miss the first pasted command.
    event = "VeryLazy",
    version = "1.*",
    opts = {
        enabled = function()
            return false
        end,
        sources = {
            providers = { cmdline = { override = { get_completions = complete_cmdline } } },
        },
        cmdline = {
            sources = { "cmdline" },
            keymap = {
                ["<Tab>"] = { "select_and_accept", "show_and_insert_or_accept_single" },
                ["<C-j>"] = { "select_next", "fallback" },
                ["<C-k>"] = { "select_prev", "fallback" },
                ["<CR>"] = {
                    function(cmp)
                        -- Expand abbreviations after a selection. Otherwise use normal Enter.
                        return cmp.accept({
                            callback = function()
                                vim.api.nvim_feedkeys(vim.keycode("<C-]><CR>"), "n", false)
                            end,
                        })
                    end,
                    "fallback",
                },
            },
            completion = {
                list = { selection = { preselect = false } },
                menu = { auto_show = show_menu },
            },
        },
    },
}
