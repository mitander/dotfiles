local kind_labels = {
    Constant = "const",
    Constructor = "ctor",
    EnumMember = "variant",
    Function = "fn",
    Method = "fn",
    Property = "prop",
    StaticMethod = "fn",
    TypeAlias = "type",
}

local function kind_detail(kind, bufnr, symbol)
    local ft = vim.bo[bufnr].filetype
    if ft == "markdown" or ft == "norg" then
        symbol.detail = nil
    else
        symbol.detail = ft == "rust" and kind == "Interface" and "Trait" or kind
    end
    return ""
end

return {
    "hedyhli/outline.nvim",
    cmd = {
        "Outline",
        "OutlineOpen",
        "OutlineClose",
        "OutlineFocusOutline",
        "OutlineFocusCode",
        "OutlineFocus",
        "OutlineStatus",
        "OutlineFollow",
        "OutlineRefresh",
    },
    keys = {
        { "<leader>o", "<cmd>Outline<cr>", desc = "Toggle Outline" },
    },
    config = function(_, opts)
        require("outline").setup(opts)
        -- The pinned renderer uses OutlineDetails for every row. Keep its EOL placement
        -- and namespace, but use the syntax group Outline assigns to each symbol kind.
        local highlight = require("outline.highlight")
        local icons = require("outline.config").o.symbols.icons
        highlight.details = function(buf, kinds)
            for i, kind in ipairs(kinds) do
                if kind ~= "" then
                    local style = icons[kind == "Trait" and "Interface" or kind]
                    local label = kind_labels[kind] or kind:lower()
                    vim.api.nvim_buf_set_extmark(buf, highlight.ns.vt, i - 1, -1, {
                        virt_text = { { "\t" .. label, style and style.hl or "OutlineDetails" } },
                        virt_text_pos = "eol",
                        hl_mode = "combine",
                    })
                end
            end
        end
    end,
    opts = {
        keymaps = { goto_location = { "<CR>", "<LeftRelease>" } },
        outline_window = {
            width = 34,
            relative_width = false,
            auto_jump = true,
            jump_highlight_duration = false,
        },
        guides = { enabled = false },
        symbol_folding = {
            autofold_depth = 1,
            auto_unfold = { hovered = true, only = false },
        },
        symbols = {
            icon_fetcher = kind_detail,
            -- Keep structural kinds, including Markdown headings (reported as String).
            filter = { "Variable", "Parameter", "TypeParameter", exclude = true },
        },
    },
}
