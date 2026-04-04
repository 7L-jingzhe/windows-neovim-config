-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

local keymap = vim.keymap
local terminal = require("snacks.terminal")

-- ---------- 视觉模式 ---------- ---
-- 单行或多行移动
keymap.set("v", "J", ":m '>+1<CR>gv=gv")
keymap.set("v", "K", ":m '<-2<CR>gv=gv")

keymap.set("i", "jk", "<ESC>")

-- ---------- 正常模式 ---------- ---
-- 窗口
keymap.set("n", "<leader>sv", "<C-w>v") -- 水平新增窗口
keymap.set("n", "<leader>sh", "<C-w>s") -- 垂直新增窗口

-- 重定义打开终端的快捷键
keymap.set("n", "<c-/>", function()
  terminal.toggle()
end)
keymap.set("n", "<c-_>", function()
  terminal.toggle()
end)

-- windows: 定义运行 Python 文件的快捷键
keymap.set("n", "<leader>py", function()
  -- 保存当前文件
  vim.cmd("w")
  -- 获取当前文件的路径
  local file = vim.fn.expand("%")
  -- 获取当前文件所在目录
  local dir = vim.fn.expand("%:p:h")
  -- 获取所在盘符
  local drive_letter = dir:sub(1, 2)
  -- 拼接命令
  local cmd = string.format("%s & cd %s & uv run %s \n", drive_letter, dir, file)
  -- 打开 Snacks.terminal
  terminal.toggle()
  -- 在终端中运行 Python 文件
  vim.api.nvim_feedkeys(cmd, "n", false)
end, { desc = "Run Python file in Snacks.terminal" })

-- linux: 定义运行 Python 文件的快捷键
-- keymap.set("n", "<leader>py", function()
--   -- 保存当前文件
--   vim.cmd("w")
--   -- 获取当前文件的路径
--   local file = vim.fn.expand("%")
--   local dir = vim.fn.expand("%:p:h")
--   local cmd = string.format("cd %s && python %s \n", dir, file)
--   -- 打开 Snacks.terminal
--   terminal.toggle()
--   -- 在终端中运行 Python 文件
--   vim.api.nvim_feedkeys(cmd, "n", false)
-- end, { desc = "Run Python file in Snacks.terminal" })

-- <leader>tp: 新标签页打开 PowerShell
vim.keymap.set("n", "<leader>tp", function()
  local shell = vim.fn.executable("pwsh") == 1 and "pwsh" or "powershell"
  vim.cmd("tab terminal " .. shell)
end, { desc = "New Tab PowerShell" })

-- 终端模式下按 ESC 退出输入模式
function _G.set_terminal_esc()
  vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { buffer = true })
end
vim.cmd("autocmd TermOpen * lua set_terminal_esc()")
