local function run_command(command)
    vim.system(command, { text = true }, function(result)
        if result.code ~= 0 then
            vim.schedule(function()
                vim.notify(
                    result.stderr or "tmux command failed",
                    vim.log.levels.ERROR,
                    { title = "tmux" }
                )
            end)
        end
    end)
end

local function run_myran(args)
    if not vim.env.TMUX then
        vim.notify("Not inside tmux", vim.log.levels.WARN, { title = "tmux" })
        return
    end

    if vim.fn.executable("myran") ~= 1 then
        vim.notify("myran is not executable", vim.log.levels.ERROR, { title = "tmux" })
        return
    end

    local command = { "myran" }
    vim.list_extend(command, args)

    run_command(command)
end

local function open_project_role(role)
    return function()
        run_myran({ "role", "open", role, vim.fn.getcwd() })
    end
end

local function open_shell_popup()
    if not vim.env.TMUX then
        vim.notify("Not inside tmux", vim.log.levels.WARN, { title = "tmux" })
        return
    end

    run_command({ "tmux", "display-popup", "-E", "-d", vim.fn.getcwd(), "-w", "90%", "-h", "80%" })
end

local directions = {
    h = { edge = "pane_at_left", tmux = "L" },
    j = { edge = "pane_at_bottom", tmux = "D" },
    k = { edge = "pane_at_top", tmux = "U" },
    l = { edge = "pane_at_right", tmux = "R" },
}

local function tmux_navigate(direction)
    local current = vim.fn.win_getid()
    local target = vim.fn.win_getid(vim.fn.winnr("1" .. direction))
    if target ~= 0 and target ~= current then
        vim.fn.win_gotoid(target)
        return
    end

    if not vim.env.TMUX or not vim.env.TMUX_PANE or vim.fn.executable("tmux") ~= 1 then
        return
    end

    local spec = directions[direction]
    if not spec then
        return
    end

    -- Check the edge and select relative to the originating pane in one request.
    -- No synchronous queries on the editor's keypress path.
    local pane = vim.env.TMUX_PANE
    run_command({
        "tmux",
        "if-shell",
        "-F",
        "-t",
        pane,
        "#{" .. spec.edge .. "}",
        "",
        "select-pane -t " .. pane .. " -" .. spec.tmux,
    })
end

local function navigate(direction)
    return function()
        tmux_navigate(direction)
    end
end

return {
    "aserowy/tmux.nvim",
    event = "VeryLazy",
    init = function()
        if not vim.env.TMUX or vim.fn.executable("tmux") ~= 1 then
            return
        end

        -- Share the current clipboard, not tmux history, through Neovim's provider.
        -- Literal argv and stdin avoid a shell and keep clipboard text out of commands.
        vim.g.clipboard = {
            name = "tmux",
            copy = {
                ["+"] = { "tmux", "load-buffer", "-w", "-" },
                ["*"] = { "tmux", "load-buffer", "-w", "-" },
            },
            paste = {
                ["+"] = { "tmux", "save-buffer", "-" },
                ["*"] = { "tmux", "save-buffer", "-" },
            },
            cache_enabled = 0,
        }
        vim.opt.clipboard:append("unnamedplus")
        vim.keymap.set("x", "<LeftRelease>", "<LeftRelease>y<Cmd>lua vim.notify('Copied')<CR>", {
            desc = "Copy mouse selection",
        })
    end,
    keys = {
        {
            "<C-q>",
            function()
                vim.cmd("confirm quit")
            end,
            mode = { "n", "i", "x" },
            desc = "Close window",
        },
        { "<leader>Te", open_project_role("edit"), desc = "Tmux project nvim window" },
        { "<leader>Ts", open_project_role("term"), desc = "Tmux project shell window" },
        { "<leader>Ta", open_project_role("agent"), desc = "Tmux project pi window" },
        {
            "<leader>TA",
            function()
                run_myran({ "role", "split", "agent", vim.fn.getcwd() })
            end,
            desc = "Tmux new pi split",
        },
        { "<leader>Tt", open_project_role("tracker"), desc = "Tmux project tasks window" },
        { "<leader>Tp", open_shell_popup, desc = "Tmux shell popup" },
        { "<C-h>", navigate("h"), desc = "Tmux navigate left" },
        { "<C-j>", navigate("j"), desc = "Tmux navigate down" },
        { "<C-k>", navigate("k"), desc = "Tmux navigate up" },
        { "<C-l>", navigate("l"), desc = "Tmux navigate right" },
        { "<C-w>h", navigate("h"), desc = "Tmux navigate left" },
        { "<C-w>j", navigate("j"), desc = "Tmux navigate down" },
        { "<C-w>k", navigate("k"), desc = "Tmux navigate up" },
        { "<C-w>l", navigate("l"), desc = "Tmux navigate right" },
    },
    opts = {
        copy_sync = { enable = false },
        navigation = {
            cycle_navigation = false,
            enable_default_keybindings = false,
        },
        resize = {
            enable_default_keybindings = true,
        },
    },
}
