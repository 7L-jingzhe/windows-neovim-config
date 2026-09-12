-- Python 开发配置：LSP (pyright)、调试 (debugpy)

return {
  -- 添加 pyright 语言服务器
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        pyright = {
          settings = {
            python = {
              analysis = {
                typeCheckingMode = "off",        -- 关闭或设为 basic
                autoSearchPaths = true,
                useLibraryCodeForTypes = true,
                diagnosticMode = "workspace",
              },
            },
          },
        },
      },
    },
  },

  -- Python 调试适配器
  {
    "mfussenegger/nvim-dap-python",
    ft = "python",
    dependencies = { "mfussenegger/nvim-dap" },
    config = function()
      -- 选择 Python 调试的启动器（按优先级）：
      --   1. mason 安装 debugpy 后会提供 debugpy-adapter（跨平台，推荐，不需要自己 pip 装 debugpy）
      --   2. 系统 python / python3（要求该解释器里已经有 debugpy）
      -- 注意：Windows 上没有 "~/.virtualenvs/debugpy/bin/python" 这种路径，别写死 Linux 路径
      local launcher
      if vim.fn.executable("debugpy-adapter") == 1 then
        launcher = "debugpy-adapter"
      else
        launcher = vim.fn.exepath("python3")
        if launcher == "" then
          launcher = vim.fn.exepath("python")
        end
      end

      if not launcher or launcher == "" then
        vim.notify(
          "找不到 debugpy-adapter / python，Python 调试暂时不可用。\n"
            .. "请在 :Mason 里安装 debugpy，或把 python 加入 PATH。",
          vim.log.levels.WARN
        )
        return
      end

      require("dap-python").setup(launcher)
    end,
  },
}