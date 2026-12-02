-- LazyVim 默认键映射: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- 此处添加自定义键映射

local keymap = vim.keymap
local terminal = require("snacks.terminal")

-- ---------- 视觉模式 ----------
-- 单行/多行移动
keymap.set("v", "J", ":m '>+1<CR>gv=gv")
keymap.set("v", "K", ":m '<-2<CR>gv=gv")

-- 插入模式下 jk 快速退出
keymap.set("i", "jk", "<ESC>")

-- ---------- 正常模式 ----------
-- 分屏
keymap.set("n", "<leader>sv", "<C-w>v") -- 垂直分割
keymap.set("n", "<leader>sh", "<C-w>s") -- 水平分割

-- 终端切换（vim.g.term_shell = "cmd /c pwsh -NoLogo"，见 config/options.lua）
keymap.set("n", "<c-/>", function() terminal.toggle(vim.g.term_shell) end)
keymap.set("n", "<c-_>", function() terminal.toggle(vim.g.term_shell) end)

-- Windows: 执行当前 Python 文件（终端是 pwsh，所以用 PowerShell 语法）
keymap.set("n", "<leader>py", function()
  vim.cmd("w")
  local file = vim.fn.expand("%")
  local dir = vim.fn.expand("%:p:h")
  local cmd = string.format('Set-Location -LiteralPath "%s"; uv run "%s"\n', dir, file)
  terminal.toggle(vim.g.term_shell)
  vim.api.nvim_feedkeys(cmd, "n", false)
end, { desc = "Run Python file in terminal" })

-- 新标签页打开 PowerShell（PowerShell 7，oh-my-posh 主题生效）
vim.keymap.set("n", "<leader>tp", function()
  vim.cmd("tab terminal " .. vim.g.term_shell)
end, { desc = "New Tab PowerShell" })

-- 新标签页打开 wsl
vim.keymap.set("n", "<leader>tu", function()
  vim.cmd("tab terminal " .. (vim.fn.executable("wsl") == 1 and "wsl" or ""))
end, { desc = "New Tab wsl" })

-- 终端模式下按 ESC 退出输入模式
function _G.set_terminal_esc()
  vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { buffer = true })
end
vim.cmd("autocmd TermOpen * lua set_terminal_esc()")
