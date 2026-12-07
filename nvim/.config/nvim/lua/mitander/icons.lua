local M = { directory = "", open_directory = "" }

-- Everything else keeps the glyph selected by nvim-web-devicons.
local overrides = { Default = "", RazorPage = "󱦗" }
for glyph, names in pairs({
    [""] = "BunLockfile MixLock PNPMLock PackageLockJson",
    [""] = [[
        Babelrc BitbucketPipelinesConfig ClangConfig CommitlintConfig EditorConfig FreeCADConfig
        GitAttributes GitIgnore GitModules GitlabCI GradleSettings I18nConfig LXDEConfigFile LXQtConfigFile
        NextConfigCjs NextConfigJs NextConfigTs NuxtConfig PNPMWorkspace PackageJson PlaywrightConfig
        PreCommitConfig PrettierConfig PrettierIgnore PrismaConfig SettingsJson SvelteConfig TSConfig
        TailwindConfig TaskfileConfig Toml ViteConfig VitestConfig WranglerConfig Yaml Yml
    ]],
}) do
    for name in names:gmatch("%S+") do
        overrides[name] = glyph
    end
end

function M.apply_glyphs(provider)
    for _, icon in pairs(provider.get_icons()) do
        icon.icon = overrides[icon.name] or icon.icon
    end
end

return M
