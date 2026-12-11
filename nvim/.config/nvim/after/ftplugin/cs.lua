-- :make builds the solution and fills the quickfix list. Roslyn only diagnoses open files.
vim.cmd.compiler("dotnet")
-- MSBuild defaults to a worker per core that lingers after the build. Use half the cores at
-- the lowest priority so the desktop stays responsive, and let workers exit with the build.
local build_workers = math.max(1, math.floor(vim.uv.available_parallelism() / 2))
vim.bo.makeprg = ("nice -n 19 %s -m:%d -nodeReuse:false"):format(vim.bo.makeprg, build_workers)

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
    .. "setlocal makeprg< errorformat< | unlet! b:current_compiler"
