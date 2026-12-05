local kind_icons = {
    Text = "󰊄",
    Method = "󰊕",
    Function = "",
    Constructor = "",
    Field = "",
    Variable = "󰆧",
    Class = "󰌗",
    Interface = "",
    Module = "󰅩",
    Property = "",
    Unit = "󰜫",
    Value = "󰎠",
    Enum = "󰘨",
    EnumMember = "",
    Keyword = "󰌆",
    Snippet = "󰘍",
    Color = "󰏘",
    File = "",
    Folder = "",
    Reference = "󰆑",
    Constant = "󰏿",
    Struct = "󰙅",
    Event = "",
    Operator = "󰒕",
    TypeParameter = "",
}

local quiet_cmdline_commands = {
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

local function should_show_cmdline_menu(ctx)
    if vim.fn.getcmdtype() ~= ":" then
        return false
    end

    local line = vim.trim(ctx.line or "")
    if line == "" then
        return false
    end

    -- Keep routine, complete write/quit commands quiet. This is intentionally
    -- an exact allowlist: partial and unrelated short commands still complete.
    local command = line:match("^([%a]+)!?$")
    return not (command and quiet_cmdline_commands[command:lower()])
end

local path_completion = { file = true, dir = true, file_in_path = true, dir_in_path = true }

local function complete_cmdline(source, ctx, callback)
    local line = ctx.line
    if
        ctx.mode ~= "cmdline"
        or vim.fn.getcmdtype() ~= ":"
        or ctx.cursor[2] ~= #line
        or line:sub(-1) ~= "/"
        or not path_completion[vim.fn.getcompletiontype(line)]
    then
        return source:get_completions(ctx, callback)
    end

    -- Ask Ex with a leading dot so directory-only commands and 'wildignore' still apply.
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
    event = { "InsertEnter", "CmdlineEnter" },
    dependencies = "rafamadriz/friendly-snippets",
    version = "1.*",
    opts = {
        keymap = {
            preset = "none",
            ["<C-n>"] = { "select_next", "fallback" },
            ["<C-p>"] = { "select_prev", "fallback" },
            ["<C-j>"] = { "select_next", "fallback" },
            ["<C-k>"] = { "select_prev", "fallback" },
            ["<C-u>"] = { "scroll_documentation_up", "fallback" },
            ["<C-d>"] = { "scroll_documentation_down", "fallback" },
            ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
            -- cancel restores the text from before auto_insert previewed an item.
            ["<C-e>"] = { "cancel", "fallback" },
            ["<CR>"] = { "accept", "fallback" },
            -- Accept the highlighted item, or the first one when nothing is highlighted.
            -- Inside a snippet, only accept an explicit selection so <Tab> still jumps.
            -- Accepting a directory inserts its trailing "/", which reopens the menu inside it.
            ["<Tab>"] = {
                function(cmp)
                    if cmp.snippet_active() then
                        return cmp.accept()
                    end
                    return cmp.select_and_accept()
                end,
                "snippet_forward",
                "fallback",
            },
            ["<S-Tab>"] = { "snippet_backward", "fallback" },
        },
        appearance = {
            -- Flume styles CmpItem* but not BlinkCmp*. Deprecated upstream; drop it once
            -- flume links the BlinkCmp groups (that change needs new showcase captures).
            use_nvim_cmp_as_default = true,
            nerd_font_variant = "mono",
        },
        sources = {
            default = { "lsp", "path", "snippets", "buffer" },
            providers = {
                cmdline = { override = { get_completions = complete_cmdline } },
                buffer = {
                    max_items = 5,
                    opts = {
                        get_bufnrs = function()
                            return require("mitander.buffer_limits").completion_buffers()
                        end,
                    },
                },
                snippets = {
                    -- After a trigger character such as "/" the keyword is empty and every
                    -- snippet matches, burying the directory listing.
                    min_keyword_length = 1,
                },
                path = {
                    opts = {
                        trailing_slash = true,
                        label_trailing_slash = true,
                    },
                },
            },
        },
        cmdline = {
            -- Buffer words are noise when typing Ex commands.
            sources = { "cmdline" },
            keymap = {
                -- Same as insert mode: accept, and descend when the item is a directory.
                -- Hidden menu keeps the preset: open it, or complete a lone match.
                ["<Tab>"] = { "select_and_accept", "show_and_insert_or_accept_single" },
                ["<C-j>"] = { "select_next", "fallback" },
                ["<C-k>"] = { "select_prev", "fallback" },
                -- The cmdline preset does not inherit the top-level <CR> map.
                -- Accept the highlighted item and execute it in one keypress.
                -- Mapped and noremap keys never expand abbreviations such as :W or :mes, and
                -- blink's accept_and_enter feeds a noremap <CR>. <C-]> is the one key that
                -- expands them, so feed it before executing, with or without a selection.
                ["<CR>"] = {
                    function(cmp)
                        local function enter()
                            vim.api.nvim_feedkeys(vim.keycode("<C-]><CR>"), "n", false)
                        end
                        if not cmp.accept({ callback = enter }) then
                            enter()
                        end
                        return true
                    end,
                },
            },
            completion = {
                -- Cmdline mode has its own defaults (preselect = true) and does not
                -- inherit completion.list below. Without this, <CR> accepts the first
                -- candidate instead of running the typed or pasted command.
                list = {
                    selection = {
                        preselect = false,
                        auto_insert = true,
                    },
                },
                menu = {
                    auto_show = should_show_cmdline_menu,
                },
            },
        },
        completion = {
            list = {
                selection = {
                    -- Start unselected. Preview only after explicit menu navigation.
                    preselect = false,
                    auto_insert = true,
                },
            },
            accept = {
                auto_brackets = {
                    enabled = true,
                },
            },
            menu = {
                border = "single",
                winhighlight = "Normal:Normal,FloatBorder:FloatBorder,CursorLine:Visual,Search:None",
                scrolloff = 2,
                draw = {
                    columns = { { "kind_icon" }, { "label", "label_description", gap = 1 } },
                    components = {
                        kind_icon = {
                            text = function(ctx)
                                return kind_icons[ctx.kind] or ctx.kind
                            end,
                        },
                    },
                },
            },
            documentation = {
                auto_show = true,
                auto_show_delay_ms = 200,
                window = {
                    border = "single",
                    winhighlight = "Normal:Normal,FloatBorder:FloatBorder,CursorLine:Visual,Search:None",
                },
            },
            ghost_text = {
                enabled = false,
            },
        },
        signature = {
            enabled = false,
        },
    },
}
