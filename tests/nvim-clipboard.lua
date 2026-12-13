-- Exercise literal clipboard transfers on a private tmux server with no clients.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local socket = "dotfiles-clipboard-" .. vim.fn.getpid()
local function tmux(...)
    local result = vim.system({ "tmux", "-L", socket, ... }, { text = true }):wait()
    assert(result.code == 0, result.stderr)
    return result.stdout
end

vim.env.TMUX = nil
tmux("-f", "/dev/null", "new-session", "-d", "-s", "test", "sleep", "300")
local ok, err = xpcall(function()
    vim.env.TMUX = vim.trim(tmux("display-message", "-p", "#{socket_path},#{pid},0"))
    dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/tmux.lua").init()
    assert(vim.fn.has("clipboard") == 1)

    local payload = [[$(echo expanded) `false` ; "quoted" \ text]]
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { payload, "private" })
    vim.cmd("normal! ggyy")
    assert(tmux("save-buffer", "-") == payload .. "\n", "clipboard text was altered")
    vim.cmd('normal! j"ayy')
    assert(tmux("save-buffer", "-") == payload .. "\n", "named yank replaced the clipboard")

    -- An outside copy must reach paste without overwriting local register history.
    tmux("set-buffer", "outside")
    vim.cmd("normal! $p")
    assert(vim.api.nvim_get_current_line() == "privateoutside")
    assert(vim.fn.getreg("a") == "private\n" and vim.fn.getreg("0") == payload .. "\n")
end, debug.traceback)
tmux("kill-server")
assert(ok, err)
print("PASS: literal tmux clipboard transfers and private register history")
