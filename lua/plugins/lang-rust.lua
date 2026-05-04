-- Rust 开发配置：LSP (rust-analyzer)、调试 (codelldb)、格式化 (rustfmt)

return {
  {
    "simrat39/rust-tools.nvim",
    dependencies = {
      "neovim/nvim-lspconfig",
      "nvim-lua/plenary.nvim",
      "mfussenegger/nvim-dap",
    },
    ft = "rust",
    config = function()
      local rt = require("rust-tools")
      rt.setup({
        server = {
          on_attach = function(_, bufnr)
            vim.keymap.set("n", "<leader>rc", rt.open_cargo_toml.open_cargo_toml, { buffer = bufnr, desc = "Open Cargo.toml" })
            vim.keymap.set("n", "<leader>rr", rt.runnables.runnables, { buffer = bufnr, desc = "Run Runnables" })
            vim.keymap.set("n", "<leader>rd", rt.debuggables.debuggables, { buffer = bufnr, desc = "Debug Debuggables" })
            vim.keymap.set("n", "<leader>re", rt.expand_macro.expand_macro, { buffer = bufnr, desc = "Expand Macro" })
          end,
          settings = {
            ["rust-analyzer"] = {
              cargo = { allFeatures = true, autoReload = true },
              checkOnSave = { enable = true, command = "check" },
              procMacro = { enable = true },
              inlayHints = { enable = true, typeHints = true, parameterHints = true },
            },
          },
        },
        dap = {
          adapter = {
            type = "server",
            port = "${port}",
            host = "127.0.0.1",
            executable = {
              command = require("mason-registry").get_package("codelldb"):get_install_path()
                .. "\\extension\\adapter\\codelldb.exe",
              args = { "--port", "${port}" },
            },
          },
        },
      })
      rt.inlay_hints.enable()
    end,
  },

  -- Rust 格式化
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        rust = { "rustfmt" },
      },
    },
  },

  -- Treesitter 语法高亮与折叠
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = { "rust" },
      highlight = { enable = true, additional_vim_regex_highlighting = false },
      fold = { enable = true },
    },
  },
}