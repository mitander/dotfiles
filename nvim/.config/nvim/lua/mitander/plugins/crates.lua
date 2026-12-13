local function cargo_keymaps(buf)
    local crates = require("crates")
    local function map(mode, key, action, desc)
        vim.keymap.set(mode, key, action, { buffer = buf, silent = true, desc = desc })
    end

    map("n", "<leader>cv", crates.show_versions_popup, "Show crate versions")
    map("n", "<leader>cf", crates.show_features_popup, "Show crate features")
    map("n", "<leader>cd", crates.show_dependencies_popup, "Show crate dependencies")
    map("n", "<leader>cu", crates.update_crate, "Update crate within constraints")
    map("x", "<leader>cu", crates.update_crates, "Update selected crates within constraints")
    map("n", "<leader>cU", crates.upgrade_crate, "Upgrade crate to latest")
    map("x", "<leader>cU", crates.upgrade_crates, "Upgrade selected crates to latest")
end

return {
    "saecki/crates.nvim",
    lazy = true,
    init = function()
        vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
            group = vim.api.nvim_create_augroup("CargoManifest", { clear = true }),
            pattern = "Cargo.toml",
            callback = function(event)
                -- Setup attaches the first manifest. After that crates.nvim only handles reads.
                if not package.loaded.crates then
                    require("crates")
                elseif event.event == "BufNewFile" then
                    vim.api.nvim_exec_autocmds("BufReadPost", {
                        group = "Crates",
                        buf = event.buf,
                        modeline = false,
                    })
                end
            end,
        })
    end,
    opts = {
        on_attach = cargo_keymaps,
        autoupdate_throttle = 50,
        max_parallel_requests = 32,
        popup = { show_version_date = true },
        completion = { crates = { max_results = 30 } },
        lsp = { enabled = true, actions = true, completion = true, hover = true },
    },
}
