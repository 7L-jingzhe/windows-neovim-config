-- LazyVim 默认选项参考: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
local opt = vim.opt

-- 自动折行
opt.wrap = true

-- 缩进设置
opt.tabstop = 4
opt.shiftwidth = 4
opt.expandtab = true
opt.autoindent = true

-- 禁用所有文件类型的自动注释符号 (继续下一行注释时不再自动插入注释符)
vim.api.nvim_create_autocmd("FileType", {
  pattern = "*",
  callback = function()
    vim.opt.formatoptions:remove({ "c", "r", "o" })
  end,
})

-- 注意：C/C++ 的注释风格已由 plugins/comment.lua 中的 nvim-ts-context-commentstring 智能处理，
-- 不要在这里强制设置 commentstring，否则会与 treesitter 上下文冲突。