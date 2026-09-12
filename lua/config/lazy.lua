-- ~\AppData\Local\nvim\lua\config\lazy.lua
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
  spec = {
    -- ① LazyVim 基础
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },

    -- 对几个超大仓库启用浅克隆，只拉最新版
    { "nvim-treesitter/nvim-treesitter", lazy = true }, -- 占位，让 lazy.nvim 知道它
    { "nvim-lspconfig", lazy = true },
    
    -- ② 所有 extras（必须放在 plugins 之前）
    { import = "lazyvim.plugins.extras.lang.clangd" },
    -- 如有其他 extras 也加在这里，例如：
    -- { import = "lazyvim.plugins.extras.lang.json" },

    -- ③ 你自己的插件
    { import = "plugins" },
  },
  defaults = {
    lazy = false,
    version = false,
  },
  install = {
    colorscheme = { "tokyonight", "habamax" },
  },
  checker = { enabled = true },
  -- 修改 lua/plugins/*.lua 后 lazy 会自动重载 spec（很好用），默认还会弹一条
  -- "# Config Change Detected. Reloading..." 提示；这里只是把这条提示静音，
  -- 自动重载本身仍然生效。想连自动重载一起关掉就写 enabled = false。
  change_detection = { notify = false },
  performance = {
    rtp = {
      disabled_plugins = { "gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
    },
  },
  git = {
    timeout = 600,
    -- url_format = "https://bgithub.xyz/%s.git", -- 使用 bgithub.xyz 镜像
    -- 或者使用 ghproxy.net：
    -- url_format = "https://ghproxy.net/https://github.com/%s.git",
    url_format = "https://gh-proxy.com/https://github.com/%s.git",
  },
})