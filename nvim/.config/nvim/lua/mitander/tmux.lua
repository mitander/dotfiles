local M = {}

function M.run(command)
    if not vim.env.TMUX then
        vim.notify("Not inside tmux", vim.log.levels.WARN, { title = "tmux" })
        return
    end

    local program = command[1]
    if vim.fn.executable(program) ~= 1 then
        vim.notify(program .. " is not executable", vim.log.levels.ERROR, { title = program })
        return
    end

    vim.system(command, { text = true }, function(result)
        if result.code == 0 then
            return
        end

        vim.schedule(function()
            local message = result.stderr
            if not message or message == "" then
                message = result.stdout
            end
            if not message or message == "" then
                message = program .. " command failed"
            end
            vim.notify(message, vim.log.levels.ERROR, { title = program })
        end)
    end)
end

function M.role(action, role)
    -- Omit the path so Myran uses the calling pane's Workspace, even after BufEnter changes cwd.
    M.run({ "myran", "role", action, role })
end

return M
