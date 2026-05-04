-- 全局调试器配置，覆盖 LazyVim 可能存在的错误 setup 调用
return {
  {
    "mfussenegger/nvim-dap",
    config = function()
      local dap = require("dap")
      -- 常用键映射（示例）
      vim.keymap.set("n", "<F5>", dap.continue, { desc = "DAP: 继续" })
      vim.keymap.set("n", "<F10>", dap.step_over, { desc = "DAP: 步过" })
      vim.keymap.set("n", "<F11>", dap.step_into, { desc = "DAP: 步入" })
      vim.keymap.set("n", "<F12>", dap.step_out, { desc = "DAP: 步出" })
      vim.keymap.set("n", "<leader>db", dap.toggle_breakpoint, { desc = "DAP: 切换断点" })
      vim.keymap.set("n", "<leader>dB", function() dap.set_breakpoint(vim.fn.input("条件: ")) end,
        { desc = "DAP: 条件断点" })
      vim.keymap.set("n", "<leader>dr", dap.repl.open, { desc = "DAP: 打开 REPL" })
      -- 在此添加更多全局适配器或配置
    end,
  },
}