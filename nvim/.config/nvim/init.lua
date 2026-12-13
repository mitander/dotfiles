-- Options
vim.opt.swapfile = false
vim.opt.undofile = true
vim.opt.undodir = os.getenv("HOME") .. "/.vim/tmp/undodir"

vim.opt.mouse = "a"
vim.opt.tabstop = 4
vim.opt.softtabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true
vim.opt.smartindent = true
vim.opt.formatoptions = "rqnlj"
vim.opt.virtualedit = "block"
vim.opt.jumpoptions = "stack,clean,view"
vim.opt.switchbuf:append("usetab")

vim.opt.smartcase = true
vim.opt.ignorecase = true
vim.opt.gdefault = true

-- Windows
vim.opt.splitbelow = true
vim.opt.splitright = true
vim.opt.number = true
vim.opt.termguicolors = true
vim.opt.signcolumn = "yes"
vim.opt.cursorline = true
vim.opt.scrolloff = 8
if vim.fn.exists("+scrolloffpad") == 1 then
    vim.opt.scrolloffpad = 1
end
vim.opt.breakindent = true
vim.opt.linebreak = true
vim.opt.showcmd = false
vim.opt.showmode = false
vim.opt.shortmess:append("casI")

vim.opt.fillchars = {
    fold = " ",
    vert = "┃",
    horiz = "━",
    horizup = "┻",
    horizdown = "┳",
    vertleft = "┫",
    vertright = "┣",
    verthoriz = "╋",
}

vim.opt.synmaxcol = 300
vim.opt.updatetime = 200
vim.opt.timeoutlen = 300
require("mitander.buffer_limits").setup_treesitter()
require("mitander.completion").setup()

-- fzf-lua expects sh quoting, not fish.
vim.opt.shell = "/bin/sh"

-- Key mappings
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Disable macro recording without losing the command and search history windows.
vim.keymap.set("n", "q", "<nop>")
vim.keymap.set("n", "q:", "q:")
vim.keymap.set("n", "q/", "q/")
if vim.fn.has("nvim-0.13") == 1 then
    vim.keymap.set({ "n", "x" }, "<leader>m", "Q", { desc = "Place multicursors" })
    vim.keymap.set("n", "q=", "q=", { desc = "Toggle multicursor follow" })
    -- Earlier versions restart without restoring the session.
    vim.keymap.set("n", "<leader>rl", "<cmd>restart<cr>", { desc = "Restart Neovim" })
end

-- Expand %% to the current file's directory or the directory shown in Oil.
vim.cmd.cabbr({
    args = { "<expr>", "%%", "&filetype == 'oil' ? bufname('%')[6:] : expand('%:p:h')" },
})

-- Only expand whole Ex commands, never search patterns or arguments.
local function command_alias(typed, command)
    vim.keymap.set("ca", typed, function()
        return vim.fn.getcmdtype() == ":" and vim.fn.getcmdline() == typed and command or typed
    end, { expr = true })
end

for typed, command in pairs({ W = "w", Q = "q", Wq = "wq", wQ = "wq", WQ = "wq" }) do
    command_alias(typed, command)
end
for _, name in ipairs({ "mes", "mess", "messa", "messag", "message", "messages" }) do
    command_alias(name, "Messages")
end

-- Bash-style command-line shortcuts
vim.keymap.set("c", "<c-a>", "<home>")
vim.keymap.set("c", "<c-b>", "<left>")
vim.keymap.set("c", "<c-f>", "<right>")
vim.keymap.set("c", "<c-d>", "<delete>")
vim.keymap.set("c", "<m-b>", "<s-left>")
vim.keymap.set("c", "<m-f>", "<s-right>")
vim.keymap.set("c", "<m-d>", "<s-right><delete>")
vim.keymap.set("c", "<esc>b", "<s-left>")
vim.keymap.set("c", "<esc>f", "<s-right>")
vim.keymap.set("c", "<esc>d", "<s-right><delete>")
vim.keymap.set("c", "<c-g>", "<c-c>")

vim.keymap.set("c", "<enter>", function()
    local command_type = vim.fn.getcmdtype()
    if command_type == ":" then
        -- Expand abbreviations even before Blink finishes loading.
        return "<C-]><CR>"
    end
    if command_type ~= "/" and command_type ~= "?" then
        return "<cr>"
    end

    -- Keep failed searches in history without the error.
    local pattern = vim.fn.getcmdline()
    if pattern == "" then
        return "<cr>"
    end

    local flags = command_type == "?" and "bn" or "n"
    local ok, line = pcall(vim.fn.search, pattern, flags)
    if ok and line == 0 then
        pcall(vim.fn.histadd, command_type, pattern)
        vim.fn.setreg("/", pattern)
        return "<c-c>"
    end

    return "<cr>"
end, { expr = true, desc = "Cancel failed searches silently" })

-- Wrapped lines
vim.keymap.set("n", "j", "gj")
vim.keymap.set("n", "k", "gk")

vim.keymap.set("n", "<leader>/", "gcc", { remap = true, silent = true })
vim.keymap.set("v", "<leader>/", "gc", { remap = true, silent = true })

-- Keep the selection active for repeated indents.
vim.keymap.set("v", "<", "<gv")
vim.keymap.set("v", ">", ">gv")
vim.keymap.set("v", "<tab>", ">gv")
vim.keymap.set("v", "<s-tab>", "<gv")

-- Keep the stock redraw and cleanup before tmux takes over Ctrl-L.
vim.keymap.set("n", "<enter>", vim.fn.maparg("<C-l>", "n"))

-- Tabs
vim.keymap.set("n", "<s-h>", vim.cmd.tabp)
vim.keymap.set("n", "<s-l>", vim.cmd.tabn)
vim.keymap.set("n", "<s-q>", vim.cmd.tabc)
vim.keymap.set("n", "<c-t>", vim.cmd.tabe)

vim.keymap.set("n", "<leader><enter>", vim.cmd.make)
vim.keymap.set("n", "<leader>u", function()
    require("undotree").open({ command = "topleft 40vnew" })
end, { desc = "Toggle undo tree" })

-- Cursor position after joins, scrolling and searches
vim.keymap.set("n", "J", "mzJ`z")
vim.keymap.set("n", "<c-d>", "<c-d>zz")
vim.keymap.set("n", "<c-u>", "<c-u>zz")
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")

vim.keymap.set("n", "<leader>.", function()
    vim.opt_local.colorcolumn = vim.wo.colorcolumn:match("^[^,]+") == "100" and "" or "100"
end, { desc = "Toggle colorcolumn" })

-- Prefill the replacement with the word under the cursor.
vim.keymap.set("n", "<leader>rw", [[*N:s//<c-r>=expand("<cword>")<enter>]])

local group = vim.api.nvim_create_augroup("mitander", { clear = true })

-- Welcome message
local welcome_messages = {
    "slow down and make the small thing work",
    "boring code is a kindness",
    "fun counts",
    "it is only computer",
    "technology is cool and so are small steps",
    "read the error, not your fears",
    "make it work, make it clear, then stop",
    "pragmatic beats impressive",
    "touch grass, then touch keys",
    "ship the simple thing",
    "computers are toys and tools",
    "leave the code calmer than you found it",
    "every bug is a little door",
    "small programs are real programs",
    "enjoy the machine",
    "build gently",
    "keep the sharp edges kind",
    "the terminal is a place to play",
}

local function show_welcome()
    if
        vim.fn.argc() > 0
        or vim.api.nvim_buf_get_name(0) ~= ""
        or vim.api.nvim_buf_line_count(0) ~= 1
    then
        return
    end
    if vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] ~= "" then
        return
    end

    local source_buf = vim.api.nvim_get_current_buf()
    math.randomseed(vim.uv.hrtime())
    local message = welcome_messages[math.random(#welcome_messages)]
    local width = vim.fn.strdisplaywidth(message)

    local welcome_buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(welcome_buf, 0, -1, false, { message })
    vim.bo[welcome_buf].modifiable = false

    local welcome_win = vim.api.nvim_open_win(welcome_buf, false, {
        relative = "editor",
        row = math.max(math.floor((vim.o.lines - 1) / 2), 0),
        col = math.max(math.floor((vim.o.columns - width) / 2), 0),
        width = width,
        height = 1,
        style = "minimal",
        focusable = false,
        noautocmd = true,
        zindex = 1,
    })
    vim.wo[welcome_win].winhighlight = "Normal:WelcomeMessage,NormalFloat:WelcomeMessage"

    local function dismiss_welcome()
        if vim.api.nvim_win_is_valid(welcome_win) then
            vim.api.nvim_win_close(welcome_win, true)
        end
    end

    vim.api.nvim_create_autocmd(
        { "InsertEnter", "CmdlineEnter", "BufLeave", "WinLeave", "BufWipeout" },
        {
            group = group,
            buf = source_buf,
            once = true,
            callback = dismiss_welcome,
        }
    )
    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = group,
        once = true,
        callback = dismiss_welcome,
    })
end

local function apply_welcome_highlight()
    local flume = package.loaded.flume
    local colors = type(flume) == "table" and flume.is_active() and flume.colors or nil
    vim.api.nvim_set_hl(0, "WelcomeMessage", {
        fg = colors and colors.accent or "fg",
        bg = "bg",
        italic = true,
    })
end

apply_welcome_highlight()
vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = apply_welcome_highlight,
})
vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    callback = show_welcome,
})

-- Autocommands
vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "zig", "go", "rust", "c", "cpp" },
    callback = function()
        vim.opt_local.tabstop = 4
        vim.opt_local.shiftwidth = 4
    end,
})

-- 'listchars' belongs to the window, but the indent width belongs to the buffer.
local function indent_guides()
    local enabled = vim.bo.buftype == "" and vim.bo.filetype ~= "" and vim.bo.filetype ~= "oil"
    local guide = "▎" .. string.rep(" ", vim.fn.shiftwidth() - 1)
    for _, win in ipairs(vim.fn.win_findbuf(vim.api.nvim_get_current_buf())) do
        local options = vim.wo[win][0]
        options.list = enabled
        if enabled then
            options.listchars = "tab:  ,leadtab:▎ ,leadmultispace:" .. guide
        end
    end
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
    group = group,
    callback = indent_guides,
})
vim.api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = { "shiftwidth", "tabstop" },
    callback = indent_guides,
})

vim.api.nvim_create_autocmd("TermOpen", {
    group = group,
    callback = function()
        vim.opt_local.relativenumber = false
        vim.opt_local.number = false
    end,
})

-- Keep the current file highlighted when the tree loses focus.
vim.api.nvim_create_autocmd({ "VimEnter", "WinEnter", "BufWinEnter" }, {
    group = group,
    callback = function()
        vim.opt_local.cursorline = true
    end,
})

vim.api.nvim_create_autocmd("WinLeave", {
    group = group,
    callback = function()
        vim.opt_local.cursorline = vim.bo.filetype == "NvimTree"
    end,
})

-- Keep the project cwd for pickers and shell popups in Oil, the tree and unnamed buffers.
-- A buffer-local :bcd would fall back to the launch directory there.
vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function()
        if vim.env.NVIM_SCREENSHOT_MODE == "1" then
            return
        end

        local path = vim.api.nvim_buf_get_name(0)
        if path == "" or vim.bo.buftype ~= "" or path:match("^%w+://") then
            return
        end

        local root = vim.fs.root(path, { ".git", "Makefile" })
        if root then
            vim.api.nvim_set_current_dir(root)
        end
    end,
})

-- During `git commit`, tmux can see git instead of nvim as the foreground command.
vim.api.nvim_create_autocmd({ "VimEnter", "VimLeavePre" }, {
    group = group,
    callback = function(event)
        local pane = vim.env.TMUX_PANE
        if not pane or vim.fn.executable("tmux") ~= 1 then
            return
        end

        local entering = event.event == "VimEnter"
        vim.fn.system({
            "tmux",
            "set-option",
            entering and "-pq" or "-pu",
            "-t",
            pane,
            "@workspace_navigation",
            entering and "application" or nil,
        })
    end,
})

-- Plugins
-- Restart Neovim rather than sourcing this file twice.
local lazy_path = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
local lazy_init = lazy_path .. "/lua/lazy/init.lua"
if not vim.uv.fs_stat(lazy_init) then
    vim.fn.delete(lazy_path, "rf")
    local clone_output = vim.fn.system({
        "git",
        "clone",
        "--filter=blob:none",
        "https://github.com/folke/lazy.nvim.git",
        "--branch=stable",
        lazy_path,
    })
    if vim.v.shell_error ~= 0 then
        error("Failed to clone lazy.nvim:\n" .. clone_output)
    end
end
vim.opt.rtp:prepend(lazy_path)

require("lazy").setup({
    install = { colorscheme = {} },
    spec = "mitander.plugins",
    change_detection = { enabled = false },
    performance = {
        rtp = {
            disabled_plugins = {
                -- Oil handles directories. Neovim 0.13 split out dir and renamed zipPlugin.
                "netrwPlugin",
                "dir",
                "gzip",
                "tarPlugin",
                "zipPlugin",
                "zip",
                "tutor",
            },
        },
    },
})

-- Lazy resets runtimepath during setup.
vim.cmd.packadd("nvim.undotree")
