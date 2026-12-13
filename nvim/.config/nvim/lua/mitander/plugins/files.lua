-- Ignore floating windows when deciding whether the sidebar is the last window in its tab.
local function quit_sidebar(tab)
    if not vim.api.nvim_tabpage_is_valid(tab) then
        return
    end
    local remaining
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
        if vim.api.nvim_win_get_config(win).relative == "" then
            if remaining then
                return
            end
            remaining = win
        end
    end
    if not remaining then
        return
    end
    local filetype = vim.bo[vim.api.nvim_win_get_buf(remaining)].filetype
    if filetype ~= "NvimTree" and filetype ~= "Outline" then
        return
    end

    -- Plain :quit still checks for unsaved buffers.
    local ok, err = pcall(vim.api.nvim_win_call, remaining, function()
        vim.cmd.quit()
    end)
    if not ok then
        vim.notify(err, vim.log.levels.WARN)
    end
end

return {
    {
        "stevearc/oil.nvim",
        -- Load Oil early enough to handle `nvim .`.
        lazy = false,
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            { "-", "<cmd>Oil<cr>", desc = "Edit parent directory" },
        },
        config = function(_, opts)
            opts.columns = { { "icon", directory = require("mitander.icons").directory } }
            require("oil").setup(opts)
        end,
        opts = {
            win_options = {
                number = false,
                relativenumber = false,
            },
            delete_to_trash = true,
            skip_confirm_for_simple_edits = true,
            keymaps = {
                ["<bs>"] = "actions.parent",
                ["q"] = "actions.close",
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
        init = function()
            vim.api.nvim_create_autocmd("WinClosed", {
                group = vim.api.nvim_create_augroup("mitander_browser_quit", { clear = true }),
                callback = function(event)
                    -- WinClosed fires before removal. Capture the tab now and count windows later.
                    local tab = vim.api.nvim_win_get_tabpage(assert(tonumber(event.match)))
                    vim.schedule(function()
                        quit_sidebar(tab)
                    end)
                end,
            })
        end,
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            {
                "<C-n>",
                function()
                    local tree = require("nvim-tree.api").tree
                    if tree.is_visible() then
                        tree.close()
                        return
                    end
                    tree.open({
                        path = vim.fn.getcwd(),
                        find_file = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= "",
                        update_root = false,
                    })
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

            -- Restore guicursor when leaving the tree because it applies to all windows.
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
                -- On Neovim 0.12, blend alone has no TUI attribute ID.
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
                    -- Pass the buffer explicitly because picker previews can change focus.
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
            -- Let Oil handle directories.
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
            end,
        },
    },
}
