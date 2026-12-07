-- Print an immutable config path for this launch. Never write into Flume's published set.
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
local root = here .. "/../.."
local flume = vim.env.FLUME_RUNTIME or (root .. "/themes/flume")
vim.opt.rtp:prepend(flume)
local uv = vim.uv
local current = require("flume.state").get_current()
local palette_path = current .. "/palette.json"
if not vim.env.FLUME_DATA_DIR then
    local stat, err, code = uv.fs_lstat(current)
    if not stat then
        assert(code == "ENOENT", err)
        palette_path = flume .. "/extras/palette/flume-mesa.json" -- Match the editor before the first sync.
    end
end
local file = assert(io.open(palette_path, "rb"))
local bytes = file:read(65537)
file:close()
assert(bytes and #bytes <= 65536, "invalid palette size: " .. palette_path)
local palette = vim.json.decode(bytes)
assert(
    type(palette) == "table"
        and palette.format_version == 1
        and type(palette.colors) == "table"
        and type(palette.schema) == "string"
        and palette.schema:match("^[a-z][a-z0-9_-]*$")
        and (palette.appearance == "dark" or palette.appearance == "light"),
    "invalid semantic palette: " .. palette_path
)

local app = arg[1]
local template = assert(io.open(vim.env.DOTFILES_ICON_TEMPLATES .. "/" .. app, "rb"))
local text = assert(template:read("*a"))
template:close()
local roles = require("flume.devicon_roles")
local field = app == "yazi" and "fg = " or "color: "
local content = text:gsub(field .. '"@([^"@\n]+)@"', function(identity)
    local role = identity == "Folder" and "accent" or roles[identity] or "icon_neutral"
    local color = palette.colors[role]
    assert(
        type(color) == "string" and color:match("^#%x%x%x%x%x%x$"),
        "invalid palette color: " .. role
    )
    return field .. '"' .. color .. '"'
end)
local filename = "icons.yml"
local links, config = {}, ""
if app == "yazi" then
    -- Yazi accepts a config directory, not a theme-file argument. Keep its original plugins,
    -- keymaps and other files live. Only the combined theme is specific to this launch.
    config = assert(uv.fs_realpath(arg[2]))
    filename = "theme.toml"
    content = table.concat(vim.fn.readfile(config .. "/theme.toml"), "\n") .. "\n\n" .. content
    for name in vim.fs.dir(config) do
        if name ~= filename then
            links[#links + 1] = name
        end
    end
    table.sort(links)
end
local cache = (vim.env.XDG_CACHE_HOME or (vim.env.HOME .. "/.cache")) .. "/dotfiles/file-icons"
local key = vim.fn.sha256(vim.json.encode({ app, config, links, content }))
local dest = cache .. "/" .. key
if not uv.fs_stat(dest) then
    vim.fn.mkdir(cache, "p", 448)
    local staged = assert(uv.fs_mkdtemp(cache .. "/.stage-XXXXXX"))
    local ok, err = pcall(function()
        assert(
            vim.fn.writefile(
                vim.split(content, "\n", { plain = true }),
                staged .. "/" .. filename,
                "b"
            ) == 0
        )
        for _, name in ipairs(links) do
            assert(uv.fs_symlink(config .. "/" .. name, staged .. "/" .. name))
        end
        local published, why, code = uv.fs_rename(staged, dest)
        -- Another launcher can publish the same complete, identically keyed directory first.
        assert(published or code == "ENOTEMPTY" or code == "EEXIST", why)
    end)
    if uv.fs_stat(staged) then
        vim.fn.delete(staged, "rf")
    end
    assert(ok, err)
end
io.write(app == "yazi" and dest or (dest .. "/" .. filename))
