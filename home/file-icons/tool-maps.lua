-- Build once from the same devicons revision as Lazy. No plugin is needed by the CLI apps.
local provider_dir, preferences, output = unpack(arg)
vim.opt.rtp:prepend(provider_dir)
local provider = require("nvim-web-devicons")
provider.setup({ variant = "dark" })
local icons = dofile(preferences)
icons.apply_glyphs(provider)
local glyphs = {}
for _, icon in pairs(provider.get_icons()) do
    assert(
        not glyphs[icon.name] or glyphs[icon.name] == icon.icon,
        "ambiguous artwork: " .. icon.name
    )
    glyphs[icon.name] = icon.icon
end

local function identities(entries)
    local names = {}
    for key, icon in pairs(entries) do
        names[key] = icon.name
    end
    return names
end
local filenames = identities(provider.get_icons_by_filename())
local extensions = identities(provider.get_icons_by_extension())
-- devicons folds case at lookup. The standalone tools also need these literal spellings.
local case_aliases = [[
    .SRCINFO .Xauthority .Xresources AUTHORS AUTHORS.txt BUILD CMakeLists.txt CODE_OF_CONDUCT
    CODE_OF_CONDUCT.md COMMIT_EDITMSG Dockerfile FreeCAD.conf GNUmakefile LICENSE LICENSE.md Makefile
    PKGBUILD PrusaSlicer.ini PrusaSlicerGcodeViewer.ini QtProject.conf README README.md SECURITY SECURITY.md WORKSPACE
]]
for name in case_aliases:gmatch("%S+") do
    filenames[name] = assert(filenames[name:lower()], name)
end
for identity, names in pairs({
    Md = "AGENTS.md CODE-OF-CONDUCT.md",
    Toml = "Cargo.toml ruff.toml rust-toolchain.toml",
    Lock = "Cargo.lock flake.lock yarn.lock",
}) do
    for name in names:gmatch("%S+") do
        filenames[name] = identity
    end
end

-- Name-first matchers cannot distinguish folders by type.
local project_names = vim.tbl_extend("force", {}, filenames)
for _, name in ipairs({
    ".git",
    ".github",
    ".cargo",
    "src",
    "lib",
    "bin",
    "docs",
    "tests",
    "target",
    "dist",
    "node_modules",
}) do
    project_names[name] = "Folder"
end

local function glyph(identity)
    return identity == "Folder" and icons.directory or assert(glyphs[identity], identity)
end

-- JSON string quoting is valid for these YAML and TOML keys and glyphs.
local quote = vim.json.encode
local function entries(mapping, render)
    local lines = {}
    for _, key in ipairs(vim.fn.sort(vim.tbl_keys(mapping))) do
        lines[#lines + 1] = render(key, mapping[key])
    end
    return table.concat(lines, "\n")
end

local function lazygit()
    local function section(mapping, prefix)
        return entries(mapping, function(key, identity)
            return string.format(
                '      %s: {icon: %s, color: "@%s@"}',
                quote(prefix .. key),
                quote(glyph(identity)),
                identity
            )
        end)
    end
    return "gui:\n  customIcons:\n    filenames:\n"
        .. section(project_names, "")
        .. "\n    extensions:\n"
        .. section(extensions, ".")
        .. "\n"
end

local function yazi()
    local function section(mapping)
        return entries(mapping, function(key, identity)
            return string.format(
                '  { name = %s, text = %s, fg = "@%s@" },',
                quote(key),
                quote(glyph(identity)),
                identity
            )
        end)
    end
    return table.concat({
        "# Personal file icons. Other theme sections retain Yazi's defaults.",
        "[icon]",
        string.format(
            'globs = [{ url = "*/", text = %s, fg = "@Folder@" }]',
            quote(icons.directory)
        ),
        "files = [",
        section(filenames),
        "]",
        "exts = [",
        section(extensions),
        "]",
        "prepend_conds = [",
        string.format(
            '  { if = "!dir & !link & !exec & !block & !char & !fifo & !sock & !dummy & !sticky", text = %s, fg = "@Default@" },',
            quote(glyph("Default"))
        ),
        "]",
        "",
    }, "\n")
end

local function lsd()
    local names = {}
    for key, identity in pairs(project_names) do
        local lower = key:lower()
        assert(
            not names[lower] or glyph(names[lower]) == glyph(identity),
            "conflicting lsd basename: " .. key
        )
        names[lower] = identity
    end
    local function entry(key, identity)
        return "  " .. quote(key) .. ": " .. quote(glyph(identity))
    end
    return table.concat({
        "# Personal glyphs. lsd colors icons with their filenames.",
        "name:",
        entries(names, entry),
        "extension:",
        entries(extensions, entry),
        "filetype:",
        "  dir: " .. quote(icons.directory),
        "  file: " .. quote(glyph("Default")),
        "",
    }, "\n")
end

local function write(name, text)
    local file = assert(io.open(output .. "/" .. name, "wb"))
    assert(file:write(text))
    assert(file:close())
end
write("lazygit", lazygit())
write("yazi", yazi())
write("icons.yaml", lsd())

local points = {}
local function include(symbol)
    assert(vim.fn.strchars(symbol) == 1, "expected one file icon: " .. symbol)
    points[vim.fn.char2nr(symbol)] = true
end
for _, symbol in pairs(glyphs) do
    include(symbol)
end
include(icons.directory)
include(icons.open_directory)
local codes = vim.tbl_keys(points)
table.sort(codes)
write("codepoints.txt", table.concat(
    vim.tbl_map(function(code)
        return ("%04X"):format(code)
    end, codes),
    "\n"
) .. "\n")
