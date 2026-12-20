-- Run with: nvim --clean --headless -l tests/nvim-preview.lua [plugin-directory]
-- The optional lane exercises the installed plugin, with disposable loopback sockets.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/nvim/.config/nvim/lua/?.lua;" .. package.path
local uv = vim.uv
local plugin = arg[1]
local config = { address = "127.0.0.1", port = 5500, dynamic_root = true }
local function wait_for(predicate, message)
    assert(vim.wait(2000, predicate, 5), message)
end

if not plugin then
    -- Inject failures on either side of listen(). Only the plugin handles clients.
    local server = { Server = {}, connecting_clients = {} }
    local preview, utils = {}, {}
    local failure, socket
    function server.Server:start(address, port)
        socket = assert(uv.new_tcp())
        self.server = socket
        assert(socket:bind(address, port))
        if failure == "listen" then
            return nil, "EIO: fixture listen failure"
        end
        assert(socket:listen(16, function() end))
        if failure == "startup" then
            error("fixture startup failure")
        end
    end
    function server.Server:stop()
        self.server:close()
    end
    function preview.close()
        if preview.serverObj then
            preview.serverObj:stop()
            preview.serverObj = nil
        end
    end
    function preview.start(_, port)
        utils.processes_listening_on_port(port)
        preview.serverObj = setmetatable({}, { __index = server.Server })
        preview.serverObj:start(config.address, port)
        return true
    end
    function utils.processes_listening_on_port()
        error("automatic ports must not run a shell port query")
    end
    package.loaded["livepreview.template"] = {}
    package.loaded["livepreview"] = preview
    package.loaded["livepreview.server"] = server
    package.loaded["livepreview.config"] = { config = config }
    package.loaded["livepreview.utils"] = utils
    require("mitander.preview").setup({ idle_ms = 50, poll_ms = 5 })

    local notify = vim.notify
    local ok, err = xpcall(function()
        for mode, expected in pairs({
            listen = "Preview listener is not listening",
            startup = "fixture startup failure",
        }) do
            failure = mode
            local message
            vim.notify = function(text)
                message = text
            end
            assert(preview.start("preview.md") == false)
            assert(message and message:find(expected, 1, true), message or expected)
            assert(preview.serverObj == nil and socket:is_closing(), "listener leaked")

            failure = nil
            assert(preview.start("preview.md"), "retry failed")
            assert(socket:is_active() and config.port == socket:getsockname().port)
            wait_for(function()
                return preview.serverObj == nil and socket:is_closing()
            end, "idle preview did not release its listener")
        end
    end, debug.traceback)
    vim.notify = notify
    preview.close()
    assert(ok, err)
    print("PASS: preview startup failure, retry and idle shutdown")
    return
end

vim.opt.rtp:append(plugin)
package.path = plugin .. "/lua/?.lua;" .. plugin .. "/lua/?/init.lua;" .. package.path
require("livepreview.config").set(config)
config = require("livepreview.config").config
local server = require("livepreview.server")
local preview = require("livepreview")
local utils = require("livepreview.utils")

local clients = {}
local blocker = assert(uv.new_tcp())
local directory = vim.fn.tempname()
vim.fn.mkdir(directory, "p")
local file = directory .. "/preview.md"
vim.fn.writefile({ "# Preview" }, file)
local html = directory .. "/preview.html"
vim.fn.writefile({ "<p>Preview</p>" }, html)
local function pause(ms)
    vim.wait(ms, function()
        return false
    end, 5)
end
local function connect(port)
    local client = assert(uv.new_tcp())
    clients[#clients + 1] = client
    local response = ""
    client:connect("127.0.0.1", port, function(err)
        assert(not err, err)
        client:read_start(function(_, data)
            response = response .. (data or "")
        end)
        client:write(
            "GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n"
        )
    end)
    wait_for(function()
        return response:find("HTTP/1.1 101 ", 1, true)
    end, "preview must accept a real WebSocket connection")
    return client
end

local function check()
    -- Hold the configured port to model another editor, without touching 5500.
    assert(blocker:bind("127.0.0.1", 0))
    assert(blocker:listen(16, function() end))
    config.port = blocker:getsockname().port
    local occupied_port = config.port
    require("mitander.preview").setup({ idle_ms = 200, poll_ms = 10 })
    require("mitander.preview").setup() -- must not stack wrappers
    local page =
        require("livepreview.template").toHTML("> [!WARNING]\n> **Unstable** API", "markdown")
    local render = vim.system(
        { "node", root .. "/tests/nvim-preview.mjs", plugin },
        { stdin = page }
    )
        :wait(10000)
    assert(render.code == 0, render.stderr)
    print("PASS: Markdown initial render and live updates")
    assert(preview.start(file, occupied_port))
    local first = preview.serverObj
    local first_port = config.port
    assert(first_port ~= 0 and first_port ~= occupied_port)
    assert(first.server:getsockname().ip == "127.0.0.1")
    local client = connect(first_port)
    pause(300)
    assert(preview.serverObj == first, "a connected page must prevent idle shutdown")

    local second_tab = connect(first_port)
    client:close()
    wait_for(function()
        return #server.connecting_clients == 1
    end, "closed page must be forgotten")
    pause(300)
    assert(preview.serverObj == first, "remaining tabs must keep the preview alive")
    second_tab:close()
    wait_for(function()
        return #server.connecting_clients == 0
    end, "last closed page must be forgotten")
    pause(50)
    local refreshed = connect(first_port)
    pause(300)
    assert(preview.serverObj == first, "refresh within grace must cancel shutdown")
    refreshed:close()
    wait_for(function()
        return preview.serverObj == nil
    end, "abandoned preview must stop")
    assert(first._mitander_idle_timer == nil, "idle shutdown must release its timer")

    -- Rebinding the exact port proves the listener really released it.
    local probe = assert(uv.new_tcp())
    assert(probe:bind("127.0.0.1", first_port))
    assert(probe:listen(16, function() end))
    assert(preview.start(file))
    assert(config.port ~= first_port, "new preview must not steal another listener")
    probe:close()
    wait_for(function()
        return preview.serverObj == nil
    end, "a preview with no initial browser must time out too")

    assert(preview.start(html))
    local explicit = preview.serverObj
    local timer = explicit._mitander_idle_timer
    local watcher = assert(explicit._watcher, "HTML preview must retain its watcher")
    if uv.os_uname().sysname == "Linux" then
        -- The Linux plugin wraps the native handle in its recursive watcher.
        watcher = assert(watcher.watcher)
    end
    preview.close()
    assert(timer:is_closing(), "explicit close must release the timer")
    assert(watcher:is_closing(), "explicit close must release the HTML watcher")
    assert(preview.start(file))
    local replacement = preview.serverObj
    local keepalive = connect(config.port)
    pause(300)
    assert(preview.serverObj == replacement, "old queued timers must not close a new preview")
    keepalive:close()
    preview.close()

    dofile(plugin .. "/plugin/livepreview.lua")
    dofile(root .. "/nvim/.config/nvim/lua/mitander/plugins/markdown.lua")[1].config()
    local open_browser = utils.open_browser
    local url
    utils.open_browser = function(value)
        url = value
    end
    vim.cmd("LivePreview start " .. vim.fn.fnameescape(file))
    utils.open_browser = open_browser
    local port = preview.serverObj.server:getsockname().port
    assert(
        url == ("http://127.0.0.1:%d/preview.md"):format(port),
        "browser URL must use the bound port"
    )
    vim.cmd("LivePreview close")
end

local ok, err = xpcall(check, debug.traceback)
preview.close()
for _, client in ipairs(clients) do
    if not client:is_closing() then
        client:close()
    end
end
blocker:close()
vim.fn.delete(directory, "rf")
assert(ok, err)
print("PASS: installed preview clients, browser URL and server cleanup")
