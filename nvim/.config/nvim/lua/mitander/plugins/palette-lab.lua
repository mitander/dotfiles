local dir = vim.fn.expand("~/c/p/palette-lab.nvim")

return {
    dir = dir,
    -- Local checkout only exists on some machines.
    enabled = vim.uv.fs_stat(dir) ~= nil,
    main = "palette_lab",
    cmd = { "PaletteLab", "PaletteLabSamples" },
    opts = {},
}
