-- lua/plugins/rust.lua
return {
  -- 1. 安装 rust-tools.nvim（Rust 开发增强插件，基于 rust-analyzer）
  {
    "simrat39/rust-tools.nvim",
    dependencies = {
      "neovim/nvim-lspconfig",
      "nvim-lua/plenary.nvim",
      "mfussenegger/nvim-dap", -- 调试依赖
    },
    ft = "rust", -- 仅在 rust 文件中加载
    config = function()
      local rt = require("rust-tools")

      -- 配置 rust-analyzer（LSP 核心）
      rt.setup({
        server = {
          -- LSP 附加配置（可自定义）
          on_attach = function(_, bufnr)
            -- 绑定 Rust 专属快捷键（LazyVim 已支持 leader 键，默认 \ 或 Space）
            vim.keymap.set(
              "n",
              "<leader>rc",
              rt.open_cargo_toml.open_cargo_toml,
              { buffer = bufnr, desc = "Open Cargo.toml" }
            )
            vim.keymap.set("n", "<leader>rr", rt.runnables.runnables, { buffer = bufnr, desc = "Run Rust Runnables" })
            vim.keymap.set(
              "n",
              "<leader>rd",
              rt.debuggables.debuggables,
              { buffer = bufnr, desc = "Debug Rust Debuggables" }
            )
            vim.keymap.set(
              "n",
              "<leader>re",
              rt.expand_macro.expand_macro,
              { buffer = bufnr, desc = "Expand Rust Macro" }
            )
          end,
          -- rust-analyzer 专属配置（按需调整）
          settings = {
            ["rust-analyzer"] = {
              cargo = {
                allFeatures = true, -- 启用所有 Cargo 特性
                autoReload = true, -- 自动重新加载 Cargo 配置
              },
              checkOnSave = {
                enable = true, -- 保存时执行 cargo check
                command = "check", -- 可选：clippy（更严格的代码检查）
              },
              procMacro = {
                enable = true, -- 启用过程宏支持（如 serde）
              },
              inlayHints = {
                enable = true, -- 启用内嵌提示（类型、参数名等，对 Rust 至关重要）
                typeHints = true,
                parameterHints = true,
              },
            },
          },
        },
        -- 调试配置（Windows 11 下使用 codelldb）
        dap = {
          adapter = {
            type = "server",
            port = "${port}",
            host = "127.0.0.1",
            executable = {
              -- Mason 自动安装的 codelldb 路径（Windows 11 自动适配）
              command = require("mason-registry").get_package("codelldb"):get_install_path()
                .. "\\extension\\adapter\\codelldb.exe",
              args = { "--port", "${port}" },
            },
          },
        },
      })

      -- 自动启用内嵌提示（无需手动触发）
      rt.inlay_hints.enable()
    end,
  },

  -- 2. 配置 Mason 自动安装 rust-analyzer 和 codelldb（调试工具）
  {
    "williamboman/mason.nvim",
    opts = {
      ensure_installed = {
        "rust-analyzer", -- Rust LSP 服务器
        "codelldb", -- Windows 11 下 Rust 调试工具
        "rustfmt", -- Rust 格式化工具（可选，Rust 自带，此处为 Mason 兜底）
      },
    },
  },

  -- 3. 配置 Rust 格式化（使用 rustfmt，Rust 官方格式化工具）
  {
    "stevearc/conform.nvim", -- LazyVim 默认格式化插件
    opts = {
      formatters_by_ft = {
        rust = { "rustfmt" }, -- 对 rust 文件使用 rustfmt 格式化
      },
      -- -- 可选：保存时自动格式化
      -- format_on_save = {
      --   timeout_ms = 500,
      --   lsp_fallback = true,
      -- },
    },
  },

  -- 4. （可选）增强 Rust 语法高亮与折叠
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = { "rust" }, -- 安装 rust 语法解析器
      highlight = {
        enable = true,
        additional_vim_regex_highlighting = false,
      },
      fold = {
        enable = true, -- 启用基于 Treesitter 的代码折叠
      },
    },
  },
}
