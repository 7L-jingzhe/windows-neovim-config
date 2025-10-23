return {
  -- 添加 Python LSP 配置
  -- {
  --   "neovim/nvim-lspconfig",
  --   opts = {
  --     servers = {
  --       pyright = {
  --         settings = {
  --           python = {
  --             analysis = {
  --               typeCheckingMode = "off", -- 可选：关闭类型检查（按需开启）
  --               autoSearchPaths = true,
  --               useLibraryCodeForTypes = true,
  --               diagnosticMode = "workspace", -- 或 "openFilesOnly"
  --             },
  --           },
  --         },
  --       },
  --     },
  --   },
  -- },

  -- 启用更多功能（格式化/调试）
  {
    "mfussenegger/nvim-dap-python",
    ft = "python",
    dependencies = { "mfussenegger/nvim-dap" },
    config = function()
      require("dap-python").setup("~/.virtualenvs/debugpy/bin/python")
    end,
  },
}
