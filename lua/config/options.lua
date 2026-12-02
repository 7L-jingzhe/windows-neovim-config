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

-- ===== nvim 里终端用的 shell =====
-- 你的 oh-my-posh 主题只写在 pwsh(PowerShell 7) 的 profile 里：
--   C:\Users\7L\Documents\PowerShell\Microsoft.PowerShell_profile.ps1
-- 而 Windows PowerShell 5.1 没有 profile，并且它在 nvim 的终端里会报
--   "无法加载 PSReadline 模块。控制台在未使用 PSReadline 的情况下运行。"
-- 所以 nvim 里的终端统一用 pwsh；找不到 pwsh 才退回 powershell.exe。
local uv = vim.uv or vim.loop

--- 判断路径是否真的存在：Microsoft Store 版的 pwsh 是"应用执行别名"，
--- vim.fn.executable()/exepath() 有时识别不出来，所以这里用 fs_stat 兜底
local function file_exists(path)
  if not path or path == "" then
    return false
  end
  local stat = uv.fs_stat(path)
  return stat ~= nil and stat.type == "file"
end

local function find_pwsh()
  -- 1) 和你原来能用的写法一致：PATH 上能执行就直接用 "pwsh"
  if vim.fn.executable("pwsh") == 1 then
    return "pwsh"
  end
  -- 2) PATH 上有但 executable() 判定不出来时，用 exepath 的绝对路径
  local exe = vim.fn.exepath("pwsh")
  if exe ~= "" then
    return exe
  end
  -- 3) 常见安装位置（含 Microsoft Store 版的应用执行别名）
  local localappdata = vim.env.LOCALAPPDATA or ""
  local programfiles = vim.env.ProgramFiles or "C:/Program Files"
  local candidates = {
    localappdata .. "\\Microsoft\\WindowsApps\\pwsh.exe",
    localappdata .. "\\Microsoft\\WindowsApps\\Microsoft.PowerShell_8wekyb3d8bbwe\\pwsh.exe",
    programfiles .. "\\PowerShell\\7\\pwsh.exe",
    "C:/Program Files/PowerShell/7/pwsh.exe",
    localappdata .. "\\Microsoft\\WinGet\\Links\\pwsh.exe",
    localappdata .. "\\Programs\\PowerShell\\7\\pwsh.exe",
  }
  for _, path in ipairs(candidates) do
    if file_exists(path) then
      return path
    end
  end
end

--- nvim 里开终端用的命令
---
--- 关键：Microsoft Store 版的 pwsh 是"应用执行别名"，
--- nvim 的 vim.fn.executable() / exepath() 识别不出来（但 cmd 里能跑），
--- 所以识别不到时就用 "cmd /c pwsh" 启动，保证拿到的是 PowerShell 7。
--- 只有 PowerShell 7 才会加载你配在 C:\Users\7L\Documents\PowerShell\ 下的 oh-my-posh 主题；
--- Windows PowerShell 5.1 没有那份 profile，而且它在 nvim 终端里还会报
--- "无法加载 PSReadline 模块。控制台在未使用 PSReadline 的情况下运行。"
local function term_command()
  local target = find_pwsh() or "pwsh" -- 交给 cmd 去 PATH 里找（商店版的实际可用方式）
  if target:find(" ", 1, true) then
    target = '"' .. target .. '"' -- 路径有空格时加引号
  end
  return "cmd /c " .. target .. " -NoLogo"
end

vim.g.term_shell = term_command()

-- 排查用：:TermShell 看 nvim 实际用什么命令开终端
vim.api.nvim_create_user_command("TermShell", function()
  vim.notify(
    table.concat({
      "检测到的 pwsh = " .. tostring(find_pwsh() or "（nvim 识别不到，用 cmd 兜底）"),
      "终端命令     = " .. tostring(vim.g.term_shell),
      "vim.o.shell  = " .. tostring(vim.o.shell),
    }, "\n"),
    vim.log.levels.INFO
  )
end, { desc = "Show the command used to open a terminal" })

