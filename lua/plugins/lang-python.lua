-- Python 开发配置：LSP (pyright)、调试 (debugpy)

return {
  -- 添加 pyright 语言服务器
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        pyright = {
          settings = {
            python = {
              analysis = {
                typeCheckingMode = "off",        -- 关闭或设为 basic
                autoSearchPaths = true,
                useLibraryCodeForTypes = true,
                diagnosticMode = "workspace",
              },
            },
          },
        },
      },
    },
  },

  -- Python 调试适配器
  {
    "mfussenegger/nvim-dap-python",
    ft = "python",
    dependencies = { "mfussenegger/nvim-dap" },
    config = function()
      -- Windows 注意：替换为你的 debuggy 环境路径
      require("dap-python").setup("~/.virtualenvs/debugpy/bin/python")
    end,
  },
}