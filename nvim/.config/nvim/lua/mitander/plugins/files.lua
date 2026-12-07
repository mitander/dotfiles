return {
    {
        "stevearc/oil.nvim",
        -- Oil owns directory buffers. Startup loading keeps `nvim .` reliable.
        lazy = false,
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            { "-", "<cmd>Oil<cr>", desc = "Edit parent directory" },
        },
        config = function(_, opts)
            opts.columns = { { "icon", directory = require("mitander.icons").directory } }
            require("oil").setup(opts)
            require("mitander.file_browser").setup()
        end,
        opts = {
            win_options = {
                number = false,
                relativenumber = false,
            },
            delete_to_trash = true,
            skip_confirm_for_simple_edits = true,
            keymaps = {
                ["<CR>"] = {
                    callback = function()
                        require("mitander.file_browser").select()
                    end,
                    desc = "Open entry",
                },
                ["<bs>"] = "actions.parent",
                ["q"] = {
                    callback = function()
                        require("mitander.file_browser").close()
                    end,
                    desc = "Close Oil",
                },
                ["<C-h>"] = false,
                ["<C-l>"] = false,
                ["<C-p>"] = false,
                ["."] = "actions.open_cwd",
                ["~"] = "actions.cd",
            },
            view_options = {
                show_hidden = true,
            },
        },
    },
    {
        "nvim-tree/nvim-tree.lua",
        lazy = true,
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            {
                "<C-n>",
                function()
                    require("mitander.file_browser").toggle_tree()
                end,
                desc = "Toggle project tree and reveal current file",
            },
        },
        config = function(_, opts)
            local api = require("nvim-tree.api")
            vim.api.nvim_set_hl(0, "NvimTreeActiveFile", { default = true, link = "CursorLine" })
            local active_file = api.Decorator:extend()
            function active_file:new()
                self.enabled = true
                self.highlight_range = "all"
                self.path = vim.t.tree_active_path
            end
            function active_file:highlight_group(node)
                if self.path and (node.absolute_path == self.path or node.link_to == self.path) then
                    return "NvimTreeActiveFile"
                end
            end

            local icons = require("mitander.icons")
            opts.renderer = {
                add_trailing = true,
                icons = {
                    glyphs = {
                        folder = {
                            default = icons.directory,
                            empty = icons.directory,
                            open = icons.open_directory,
                            empty_open = icons.open_directory,
                        },
                    },
                },
                decorators = {
                    "Git",
                    "Open",
                    "Hidden",
                    "Modified",
                    "Bookmark",
                    "Diagnostics",
                    "Copied",
                    "Cut",
                    active_file,
                },
            }
            require("nvim-tree").setup(opts)

            -- guicursor is global. Hide only the navigation cursor, not the
            -- command-line cursor when searching or renaming from the tree.
            local saved_cursor
            local function tree_cursor()
                if vim.bo.filetype == "NvimTree" then
                    if saved_cursor == nil then
                        saved_cursor = vim.o.guicursor
                        vim.opt.guicursor:append("n:TreeHiddenCursor")
                    end
                elseif saved_cursor ~= nil then
                    vim.o.guicursor = saved_cursor
                    saved_cursor = nil
                end
            end
            local cursor_group = vim.api.nvim_create_augroup("ProjectTreeCursor", { clear = true })
            local function cursor_highlight()
                -- A blend-only group has no TUI attribute ID on Neovim 0.12.
                vim.api.nvim_set_hl(0, "TreeHiddenCursor", { reverse = true, blend = 100 })
            end
            cursor_highlight()
            vim.api.nvim_create_autocmd(
                "ColorScheme",
                { group = cursor_group, callback = cursor_highlight }
            )
            vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter", "FileType" }, {
                group = cursor_group,
                callback = tree_cursor,
            })
            tree_cursor()

            local function follow()
                local buf = vim.api.nvim_get_current_buf()
                if vim.bo[buf].buftype ~= "" or vim.api.nvim_win_get_config(0).relative ~= "" then
                    return
                end
                local path = vim.api.nvim_buf_get_name(buf)
                if path == "" then
                    return
                end
                vim.t.tree_active_path = vim.uv.fs_realpath(path) or path
                if api.tree.is_visible() then
                    -- Reveal the accepted buffer, not whatever a picker preview focuses later.
                    api.tree.find_file({ buf = buf, update_root = true })
                end
            end
            vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
                group = vim.api.nvim_create_augroup("ProjectTreeFollow", { clear = true }),
                callback = follow,
            })
            follow()
        end,
        opts = {
            -- Oil handles directory buffers. The tree is an on-demand visual map.
            disable_netrw = false,
            hijack_netrw = false,
            hijack_directories = { enable = false },
            view = { width = 34 },
            git = { enable = false },
            filesystem_watchers = { enable = false },
            on_attach = function(buffer)
                local api = require("nvim-tree.api")
                api.map.on_attach.default(buffer)
                vim.keymap.set("n", "l", function()
                    local node = api.tree.get_node_under_cursor()
                    if node and not (node.nodes and node.open) then
                        api.node.open.edit(node)
                    end
                end, { buffer = buffer, desc = "Expand directory or open file" })
                vim.keymap.set("n", "h", function()
                    local node = api.tree.get_node_under_cursor()
                    if node and node.nodes and node.open then
                        api.node.open.edit(node)
                    else
                        api.node.navigate.parent(node)
                    end
                end, { buffer = buffer, desc = "Collapse directory or go to parent" })
                vim.keymap.set("n", "q", api.tree.close, { buffer = buffer, desc = "Close tree" })
            end,
        },
    },
}
