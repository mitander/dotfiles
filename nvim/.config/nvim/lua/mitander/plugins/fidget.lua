local notify_log = {}
local notify_log_size = 500
-- Reuse one log entry per LSP progress task.
local keyed_entries = {}

local level_names = {}
for name, value in pairs(vim.log.levels) do
    level_names[value] = name
end

local level_highlights = {
    [vim.log.levels.ERROR] = "ErrorMsg",
    [vim.log.levels.WARN] = "WarningMsg",
    [vim.log.levels.DEBUG] = "Comment",
    [vim.log.levels.TRACE] = "Comment",
}

local function record(msg, level, opts)
    opts = type(opts) == "table" and opts or {}
    if type(level) == "string" then
        level = vim.log.levels[level:upper()]
    end
    local id = opts.key ~= nil and tostring(opts.group) .. "\0" .. tostring(opts.key) or nil
    local entry = id and keyed_entries[id]

    if not entry then
        if msg == nil then
            return
        end
        entry = {}
        table.insert(notify_log, entry)
        if id then
            keyed_entries[id] = entry
        end
        if #notify_log > notify_log_size then
            local dropped = table.remove(notify_log, 1)
            if dropped.id then
                keyed_entries[dropped.id] = nil
            end
        end
    end

    entry.id = id
    entry.time = os.date("%H:%M:%S")
    entry.level = level or entry.level or vim.log.levels.INFO
    entry.source = opts.title or opts.annote or entry.source
    entry.group = opts.group and tostring(opts.group) or entry.group
    if msg ~= nil then
        entry.message = tostring(msg)
    end
end

local function open_messages()
    local lines = { "# Notifications" }
    local highlights = { [0] = "Title" }

    for _, entry in ipairs(notify_log) do
        local header = entry.time .. " " .. (level_names[entry.level] or tostring(entry.level))
        for _, part in ipairs({ entry.group or "", entry.source or "" }) do
            if part ~= "" then
                header = header .. " " .. part
            end
        end
        for i, line in ipairs(vim.split(entry.message, "\n", { trimempty = true })) do
            table.insert(lines, (i == 1 and header .. "  " or "    ") .. line)
            highlights[#lines - 1] = level_highlights[entry.level]
        end
    end
    if #notify_log == 0 then
        table.insert(lines, "(none)")
    end

    table.insert(lines, "")
    highlights[#lines] = "Title"
    table.insert(lines, "# Messages")
    local messages = vim.split(vim.fn.execute("messages"), "\n", { trimempty = true })
    vim.list_extend(lines, #messages > 0 and messages or { "(none)" })

    vim.cmd("botright new")
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.api.nvim_buf_set_name(buf, "messages://" .. buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.wo.wrap = true

    local ns = vim.api.nvim_create_namespace("mitander_messages")
    for row, group in pairs(highlights) do
        vim.api.nvim_buf_set_extmark(buf, ns, row, 0, { line_hl_group = group })
    end

    vim.cmd("normal! G")
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf, nowait = true })
end

return {
    "j-hui/fidget.nvim",
    lazy = false,
    init = function()
        vim.api.nvim_create_user_command("Messages", open_messages, {
            desc = "Show notifications and messages",
        })
    end,
    opts = function()
        local notification = require("fidget.notification")
        local redirect = notification.options.redirect
        return {
            notification = {
                override_vim_notify = true,
                -- Record notifications for :Messages before Fidget filters them.
                redirect = function(msg, level, opts)
                    pcall(record, msg, level, opts)
                    return redirect and redirect(msg, level, opts)
                end,
                configs = {
                    default = vim.tbl_extend("force", notification.default_config, {
                        name = false,
                        icon = false,
                        debug_annote = "",
                        info_annote = "",
                        warn_annote = "",
                        error_annote = "",
                    }),
                },
            },
        }
    end,
}
