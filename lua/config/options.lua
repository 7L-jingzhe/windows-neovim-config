-- LazyVim 默认选项参考: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
local opt = vim.opt

-- .h 文件按 C 解析（默认是按 C++）。
-- 我们主要写 C，头文件里的 new / class 这类名字在 C++ 里是关键字，会被 clangd 当成错误。
-- 同时它也让 .h 走 C 那个 clangd 客户端（见 lua/plugins/lang-cpp.lua）。
vim.g.c_syntax_for_h = true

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