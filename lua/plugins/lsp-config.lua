return {

  -- Mason LSP 配置利用 Mason 自动确保您想要安装的 LSP 服务器已安装。
  {
    "williamboman/mason-lspconfig.nvim",
    config = function()
      -- 确保我们已安装语言服务器。
      require("mason-lspconfig").setup({
        ensure_installed = { "lua_ls", "jdtls" },
      })
    end,
  },

  -- 用于为我们配置Java语言服务器的实用程序插件。
  {
    "mfussenegger/nvim-jdtls",
    dependencies = {
      "mfussenegger/nvim-dap",
    },
  },
}
