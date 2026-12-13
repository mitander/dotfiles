local function workspace_role(action, role)
    return function()
        require("mitander.tmux").role(action, role)
    end
end

local function open_shell_popup()
    local tmux = require("mitander.tmux")
    tmux.run({ "tmux", "display-popup", "-E", "-d", vim.fn.getcwd(), "-w", "90%", "-h", "80%" })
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

    if not vim.env.TMUX or not vim.env.TMUX_PANE then
        return
    end

    local spec = directions[direction]
    -- Check the edge and move from the same pane in one tmux request.
    local pane = vim.env.TMUX_PANE
    require("mitander.tmux").run({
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

        -- Share the clipboard, not tmux history.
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
        { "<leader>Te", workspace_role("open", "edit"), desc = "Tmux project nvim window" },
        { "<leader>Ts", workspace_role("open", "term"), desc = "Tmux project shell window" },
        { "<leader>Ta", workspace_role("open", "agent"), desc = "Tmux project pi window" },
        { "<leader>TA", workspace_role("split", "agent"), desc = "Tmux new pi split" },
        { "<leader>Tt", workspace_role("open", "tracker"), desc = "Tmux project tasks window" },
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
