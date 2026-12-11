-- Observe the native tmux grid through Neovim's terminal, not pane-content captures.
local socket = arg[1]
local session = "scroll-meter-" .. vim.fn.getpid()
local target = session .. ":0"
local job

local function tmux(...)
    local command = { "tmux", "-L", socket }
    vim.list_extend(command, { ... })
    local output = vim.fn.system(command)
    assert(vim.v.shell_error == 0, output)
    return vim.trim(output)
end

local ok, err = xpcall(function()
    vim.o.columns, vim.o.lines = 100, 22
    vim.o.laststatus, vim.o.showtabline = 0, 0
    vim.o.termguicolors = true
    vim.o.scrolloff = 0
    vim.wo.number, vim.wo.relativenumber = false, false

    tmux(
        "new-session",
        "-d",
        "-x",
        "100",
        "-y",
        "21",
        "-s",
        session,
        'seq 1 300; printf "SCROLL_READY\n"; sleep 300'
    )

    job = vim.fn.termopen({
        "tmux",
        "-u",
        "-L",
        socket,
        "-T",
        "RGB",
        "attach-session",
        "-t",
        session,
    })
    assert(job > 0, "could not attach private terminal client")
    vim.cmd("startinsert")
    assert(
        vim.wait(3000, function()
            return table
                .concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
                :find("SCROLL_READY", 1, true)
        end, 20),
        "attached client did not render fixture"
    )

    local height, width = vim.api.nvim_win_get_height(0), vim.api.nvim_win_get_width(0)
    local function status_line()
        return vim.api.nvim_buf_get_lines(0, height - 1, height, false)[1] or ""
    end

    tmux("copy-mode", "-t", target)
    local limit =
        assert(tonumber(tmux("display-message", "-p", "-t", target, "#{copy_position_limit}")))
    assert(limit > 100, "scroll fixture needs enough history for a midpoint")
    local half = math.floor(limit / 2)
    local positions = {
        { command = "history-bottom", rail = "────◆", offset = 0 },
        { command = "scroll-up", rail = "──◆──", offset = half },
        { command = "history-top", rail = "◆────", offset = limit },
    }
    for _, position in ipairs(positions) do
        tmux(
            "send-keys",
            "-X",
            "-N",
            position.command == "scroll-up" and tostring(half) or "1",
            "-t",
            target,
            position.command
        )
        local label = position.offset .. "/" .. limit .. "  " .. position.rail
        assert(
            vim.wait(3000, function()
                return status_line():find(label, 1, true)
            end, 20),
            "status did not render " .. label .. ": " .. status_line()
        )

        local line = status_line()
        local _, label_end = line:find(label, 1, true)
        local end_column = vim.fn.strdisplaywidth(line:sub(1, assert(label_end)))
        assert(end_column == width - 2, "rail must stay two cells from the right edge")
    end

    tmux("send-keys", "-X", "-t", target, "cancel")
    assert(
        vim.wait(3000, function()
            return not status_line():find("◆", 1, true)
        end, 20),
        "status meter stayed visible after leaving copy mode"
    )
end, debug.traceback)

if job then
    vim.fn.jobstop(job)
end
vim.fn.system({ "tmux", "-L", socket, "kill-session", "-t", session })
if not ok then
    io.stderr:write(err .. "\n")
    vim.cmd("cquit 1")
end
print("PASS: native status meter shows live, midpoint and oldest positions only in copy mode")
vim.cmd("qa!")
