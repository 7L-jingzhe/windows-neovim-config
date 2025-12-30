-- 用于前端开发的配置

return {
  {
    "williamboman/mason.nvim",
    opts = {
      ensure_installed = {
        "vue-language-server",
        "eslint-lsp",
        "prettier",
        "typescript-language-server",
        "html-lsp",
        "css-lsp",
      },
    },
  },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        vue = { "prettier" },
        javascript = { "prettier" },
        typescript = { "prettier" },
        javascriptreact = { "prettier" },
        typescriptreact = { "prettier" },
        html = { "prettier" },
        css = { "prettier" },
        scss = { "prettier" },
        json = { "prettier" },
      },
      -- formatters = {
      --   prettier = {
      --     prepend_args = { "--tab-width", "4", "--use-tabs", "false" },
      --   },
      -- },
    },
  },
  -- 先配置 nvim-ts-context-commentstring
  {
    "JoosepAlviste/nvim-ts-context-commentstring",
    lazy = true,
    opts = {
      enable_autocmd = false,
    },
  },
  -- 然后配置 Comment.nvim
  {
    "numToStr/Comment.nvim",
    dependencies = { "JoosepAlviste/nvim-ts-context-commentstring" },
    opts = function()
      local commentstring_ok, commentstring = pcall(require, "ts_context_commentstring.integrations.comment_nvim")
      local pre_hook = nil

      if commentstring_ok then
        pre_hook = commentstring.create_pre_hook()
      end

      return {
        pre_hook = pre_hook,
      }
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = {
        "vue",
        "javascript",
        "typescript",
        "html",
        "css",
        "scss",
        "json",
      },
    },
  },
}
