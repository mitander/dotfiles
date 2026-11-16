return {
    "CoreyKaylor/diffbandit.nvim",
    cmd = {
        "DiffBandit",
        "DiffBanditClose",
        "DiffBanditBuffers",
        "DiffBanditFolderDiff",
        "DiffBanditGit",
        "DiffBanditGitCurrent",
        "DiffBanditCommitPanel",
        "DiffBanditGitMenu",
        "DiffBanditGitLog",
        "DiffBanditGitCommit",
        "DiffBanditGitCompare",
        "DiffBanditGitCheckout",
        "DiffBanditMerge",
    },
    keys = {
        { "<leader>gd", "<cmd>DiffBanditGit<cr>", desc = "Review Git changes" },
        { "<leader>gD", "<cmd>DiffBanditGitCurrent<cr>", desc = "Review current file changes" },
        { "<leader>gP", "<cmd>DiffBanditCommitPanel<cr>", desc = "Toggle Git commit panel" },
        { "<leader>gm", "<cmd>DiffBanditGitMenu<cr>", desc = "Git workflow menu" },
        { "<leader>gq", "<cmd>DiffBanditClose<cr>", desc = "Close DiffBandit session" },
    },
    config = function()
        require("diffbandit").setup()
    end,
}
