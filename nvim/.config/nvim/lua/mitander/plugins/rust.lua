return {
    "mrcjkb/rustaceanvim",
    version = "^9",
    -- rustaceanvim loads on FileType and starts rust-analyzer itself.
    lazy = false,
    init = function()
        vim.g.rustaceanvim = function()
            return {
                tools = { test_executor = "background" },
                server = {
                    capabilities = require("blink.cmp").get_lsp_capabilities(),
                    lspmux = { enable = false },
                    on_attach = function(_, bufnr)
                        local function map(lhs, command, desc)
                            vim.keymap.set("n", lhs, function()
                                vim.cmd.RustLsp(command)
                            end, { buffer = bufnr, desc = desc })
                        end

                        map("<leader>cr", "runnables", "Rust run targets")
                        map("<leader>cR", { "runnables", bang = true }, "Rerun Rust target")
                        map("<leader>ct", "testables", "Rust test targets")
                        map("<leader>cT", { "testables", bang = true }, "Rerun Rust tests")
                        map("<leader>cm", "expandMacro", "Expand Rust macro")
                    end,
                },
                dap = { autoload_configurations = false },
            }
        end
    end,
}
