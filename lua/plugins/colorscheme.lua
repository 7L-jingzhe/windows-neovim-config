-- ~/.config/nvim/lua/plugins/colorscheme.lua
return {
  {
    "folke/tokyonight.nvim",
    lazy = true,
    priority = 1000, -- 确保在 LazyVim 加载颜色主题之前应用
    opts = {
      -- transparent = true, -- 开启透明背景
      transparent = false, -- 关闭透明背景
      styles = {
        sidebars = "transparent", -- 让侧边栏（如 Neo-tree）也透明
        floats = "transparent",   -- 让浮动窗口也透明
      },
    },
  },
}

