-- 全局注释配置：利用 treesitter 上下文自动选择行注释/块注释

return {
  -- 配置 nvim-ts-context-commentstring 支持各种语言
  {
    "JoosepAlviste/nvim-ts-context-commentstring",
    lazy = true,
    opts = {
      enable_autocmd = false,
      config = {
        c = {
          __default = "// %s",
          __multiline = "/* %s */",
        },
        cpp = {
          __default = "// %s",
          __multiline = "/* %s */",
        },
        -- 可继续添加其他语言
      },
    },
  },

  -- Comment.nvim 使用上述上下文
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
}