-- 前端开发配置：Vue, React, TypeScript, HTML, CSS 等

return {
  -- 格式化：统一使用 prettier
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
    },
  },

  -- 注释插件：根据上下文智能切换注释风格
  {
    "JoosepAlviste/nvim-ts-context-commentstring",
    lazy = true,
    opts = {
      enable_autocmd = false,
    },
  },
  {
    "numToStr/Comment.nvim",
    dependencies = { "JoosepAlviste/nvim-ts-context-commentstring" },
    opts = function()
      local commentstring = require("ts_context_commentstring.integrations.comment_nvim")
      return {
        pre_hook = commentstring.create_pre_hook(),
      }
    end,
  },

  -- Treesitter 语法解析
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