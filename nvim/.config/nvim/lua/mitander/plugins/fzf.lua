local function reveal_in_finder(selected, opts)
    local command = { "open", "-R" }
    for _, entry in ipairs(selected) do
        local file = require("fzf-lua.path").entry_to_file(entry, opts)
        local path = file.bufname or file.path
        if path and path ~= "" and not file.terminal then
            command[#command + 1] = vim.fn.fnamemodify(path, ":p")
        end
    end
    if #command == 2 then
        return
    end
    vim.system(command, { text = true }, function(result)
        if result.code ~= 0 then
            vim.schedule(function()
                vim.notify(
                    "Finder reveal failed: " .. vim.trim(result.stderr or ""),
                    vim.log.levels.ERROR
                )
            end)
        end
    end)
end

local function project_files()
    local cwd = vim.fn.getcwd()
    local opts = { no_resume = true, cwd = cwd }
    if vim.fn.executable("git") ~= 1 then
        require("fzf-lua").files(opts)
        return
    end

    -- Ask Git for the root so linked worktrees and GIT_WORK_TREE work too.
    vim.system(
        { "git", "-C", cwd, "rev-parse", "--show-toplevel" },
        { text = true },
        vim.schedule_wrap(function(result)
            if result.code == 0 then
                opts.cwd = result.stdout:gsub("\n$", "")
            end
            require("fzf-lua").files(opts)
        end)
    )
end

local file_cmd = vim.fn.executable("fd") == 1
        and "fd --color=never --type f --hidden --follow --exclude .git"
    or nil

local function all_files()
    require("fzf-lua").files({
        no_resume = true,
        cmd = file_cmd and (file_cmd .. " --no-ignore")
            or "rg --files --no-ignore --hidden -g '!.git'",
        file_ignore_patterns = false,
    })
end

local function file_picker(cmd)
    return {
        prompt = "Files: ",
        formatter = "path.filename_first",
        previewer = "builtin",
        cmd = cmd,
        -- The Nix worker can return an empty picker.
        multiprocess = false,
        -- Pin the filename. `path.filename_first` puts a tab before the parent.
        fzf_opts = { ["--delimiter"] = "[\t]", ["--freeze-left"] = 1 },
        winopts = {
            height = 0.72,
            width = 0.82,
            row = 0.50,
            col = 0.50,
            title = " Files ",
            preview = { hidden = true },
        },
    }
end

local search_winopts = {
    height = 0.88,
    width = 0.92,
    row = 0.50,
    col = 0.50,
    title = " Search ",
    preview = {
        layout = "flex",
        flip_columns = 140,
        horizontal = "right:58%",
        vertical = "down:50%",
        scrollbar = "float",
    },
}

local grep_opts = {
    formatter = "path.filename_first",
    winopts = search_winopts,
    rg_glob = true,
    glob_flag = "--glob",
    rg_opts = "--hidden --column --line-number --no-heading"
        .. " --color=always --smart-case -g '!{.git,vendor,.vscode,.gitlab,*cache*}/*'",
}

return {
    "ibhagwan/fzf-lua",
    cmd = "FzfLua",
    init = function()
        local select = vim.ui.select
        -- Restore the original selector before loading fzf-lua, which installs its own.
        ---@diagnostic disable-next-line: duplicate-set-field
        vim.ui.select = function(items, opts, on_choice)
            vim.ui.select = select
            require("lazy").load({ plugins = { "fzf-lua" } })
            vim.ui.select(items, opts, on_choice)
        end
    end,
    keys = {
        { "<c-p>", project_files, desc = "Find project files" },
        { "<leader>P", all_files, desc = "Find all files" },
        { "<c-f>", "<cmd>FzfLua live_grep resume=true<cr>", desc = "Live grep session" },
        { "<c-b>", "<cmd>FzfLua buffers<cr>", desc = "Buffers" },
        { "<leader>h", "<cmd>FzfLua help_tags<cr>", desc = "Help tags" },
        { "<leader>d", "<cmd>FzfLua diagnostics_document<cr>", desc = "Buffer diagnostics" },
        { "<leader>D", "<cmd>FzfLua diagnostics_workspace<cr>", desc = "Workspace diagnostics" },
        { "<leader>q", "<cmd>FzfLua quickfix<cr>", desc = "Quickfix results" },
        { "<leader>Q", "<cmd>FzfLua quickfix_stack<cr>", desc = "Quickfix history" },
        { "<leader>gs", "<cmd>FzfLua git_status<cr>", desc = "Git status" },
        { "<leader>gl", "<cmd>FzfLua git_commits<cr>", desc = "Git log" },
        { "<leader>gb", "<cmd>FzfLua git_branches<cr>", desc = "Git branches" },
        { "<leader>gc", "<cmd>FzfLua git_bcommits<cr>", desc = "Buffer commits" },
        { "<leader>p", "<cmd>FzfLua tmux_buffers<cr>", desc = "Tmux buffers" },
    },
    opts = {
        fzf_colors = { true },
        fzf_opts = { ["--no-bold"] = true },
        keymap = {
            fzf = {
                true,
                ["ctrl-c"] = "clear-query",
                ["ctrl-w"] = "abort",
            },
        },
        hls = {
            backdrop = "Normal",
            border = "FloatBorder",
            preview_title = "Directory",
            preview_border = "FloatBorder",
        },
        winopts = {
            title_flags = false,
            height = 0.85,
            width = 0.80,
            row = 0.35,
            col = 0.55,
            preview = {
                layout = "flex",
                flip_columns = 130,
                scrollbar = "float",
            },
        },
        actions = {
            files = {
                true,
                ["ctrl-o"] = vim.fn.has("macunix") == 1 and reveal_in_finder or nil,
            },
            buffers = {
                true,
                ["ctrl-o"] = vim.fn.has("macunix") == 1 and reveal_in_finder or nil,
            },
        },
        previewers = {
            bat = { theme = "base16" },
            builtin = {
                snacks_image = { enabled = true, render_inline = false },
            },
        },
        files = file_picker(file_cmd),
        grep = grep_opts,
        git = {
            status = {
                prompt = "Review> ",
                cmd = "git -c color.status=false --no-optional-locks status --porcelain=v1 -uall",
                winopts = {
                    preview = { vertical = "down:70%", horizontal = "right:70%" },
                },
            },
            diff = {
                preview = "git diff --color {ref1} {ref} -- {file}",
            },
            hunks = {
                cmd = "git --no-pager diff --color=always {ref1} {ref} -- {file}",
            },
            commits = {
                winopts = { preview = { vertical = "down:60%" } },
            },
            bcommits = {
                winopts = { preview = { vertical = "down:60%" } },
            },
            branches = {
                winopts = {
                    preview = { vertical = "down:75%", horizontal = "right:75%" },
                },
            },
            files = file_picker("git ls-files --exclude-standard"),
        },
        diagnostics = { icon_padding = " " },
        -- These are Lua patterns, not globs.
        file_ignore_patterns = {
            "%.ttf$",
            "%.otf$",
            "^vendor/",
            "/vendor/",
            "^%.vscode/",
            "/%.vscode/",
            "^%.gitlab/",
            "/%.gitlab/",
            "^%.git/",
            "/%.git/",
            "^%.cache/",
            "/%.cache/",
            "__pycache__/",
        },
    },

    config = function(_, opts)
        local fzf_lua = require("fzf-lua")
        opts.dir_icon = require("mitander.icons").directory
        fzf_lua.setup(opts)

        fzf_lua.register_ui_select({ winopts = { height = 0.30, width = 0.70, row = 0.40 } })
    end,
}
