-- 终端（snacks.terminal）使用 vim.g.term_shell（见 lua/config/options.lua）
-- 它等于 "cmd /c pwsh -NoLogo"：
--   Microsoft Store 版的 pwsh 是"应用执行别名"，nvim 的 executable()/exepath() 识别不到，
--   但 cmd 能执行，所以通过 cmd 启动，确保是 PowerShell 7（你的 oh-my-posh 主题在它的 profile 里），
--   也就不会再出现 Windows PowerShell 5.1 的 "无法加载 PSReadline 模块"。
return {
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      opts.terminal = opts.terminal or {}
      opts.terminal.shell = vim.g.term_shell or vim.o.shell
      return opts
    end,
  },
}
