-- Rust 开发配置：LSP (rust-analyzer)、调试 (codelldb)、格式化 (rustfmt)

-- Rust 开发配置：LSP (rust-analyzer)、调试 (codelldb)、格式化 (rustfmt)
-- 注意：原 rust-tools.nvim 已弃用，改用 rustaceanvim

return {
  {
    "mrcjkb/rustaceanvim",
    version = "^6", -- 若拉取失败可改为 branch = "master"
    ft = "rust",
    dependencies = {
      "neovim/nvim-lspconfig",
      "mfussenegger/nvim-dap",
    },
    -- 注意：必须用 init 而不是 config。
    -- rustaceanvim 是在"插件加载时"读取 vim.g.rustaceanvim 的，写在 config 里（插件加载之后）
    -- 会被它当成"太晚设置"，配置可能不生效（:checkhealth rustaceanvim 还会报错）。
    init = function()
      -- rustaceanvim 不需要 setup()，通过 vim.g.rustaceanvim 配置
      vim.g.rustaceanvim = {
        server = {
          -- rust-analyzer 的查找 / 自动下载都在 lua/config/rust_analyzer.lua（含详细说明）：
          -- 优先用 mason 或 rustup 工具链里那份；都找不到就后台自动下载，成功后自动启动。
          cmd = function()
            return require("config.rust_analyzer").cmd()
          end,
          on_attach = function(_, bufnr)
            vim.keymap.set("n", "<leader>rc", "<cmd>RustLsp openCargo<cr>", { buffer = bufnr, desc = "Open Cargo.toml" })
            vim.keymap.set("n", "<leader>rr", "<cmd>RustLsp runnables<cr>", { buffer = bufnr, desc = "Run Runnables" })
            vim.keymap.set("n", "<leader>rd", "<cmd>RustLsp debuggables<cr>", { buffer = bufnr, desc = "Debug Debuggables" })
            vim.keymap.set("n", "<leader>re", "<cmd>RustLsp expandMacro<cr>", { buffer = bufnr, desc = "Expand Macro" })
          end,
          settings = {
            ["rust-analyzer"] = {
              cargo = { allFeatures = true, autoReload = true },
              checkOnSave = { enable = true, command = "check" },
              procMacro = { enable = true },
              inlayHints = { enable = true, typeHints = true, parameterHints = true },

              -- ↓ 打开 Rust 文件变慢的两个常见原因，这里都处理掉
              -- rust-analyzer 自带的文件监听器在 Windows 上容易卡在 "Roots Scanned"
              -- （rust-lang/rust-analyzer#12613，LazyVim 官方 lang.rust extra 也是这么设的）：
              -- 交给 Neovim 客户端监听，并把这些目录排除掉，别去扫
              files = {
                watcher = "client",
                exclude = { ".git", "target", "node_modules", "bin", "venv", ".venv", ".direnv" },
              },
              -- 依赖 crate 的 cache priming 会在打开文件时做一堆预计算，关掉能明显加快首次就绪；
              -- 代价是第一次对依赖的补全/跳转略慢一点（之后会被索引缓存覆盖）
              cachePriming = { enable = false },

              -- 如果还嫌慢：把上面的 cargo.allFeatures 改成 false（不再为所有 feature 组合分析），
              -- 或把 checkOnSave.enable 改成 false（保存时不再跑 cargo check）
            },
          },
        },
        -- rustaceanvim 会自动配置 codelldb 调试适配器。
        -- 如果自动配置失败，可取消注释并调整以下 dap 配置：
        -- dap = {
        --   adapter = {
        --     type = "server",
        --     port = "${port}",
        --     host = "127.0.0.1",
        --     executable = {
        --       command = require("mason-registry").get_package("codelldb"):get_install_path()
        --         .. "/extension/adapter/codelldb", -- Windows 下可能是 codelldb.exe
        --       args = { "--port", "${port}" },
        --     },
        --   },
        -- },
      }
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

  -- 关键：rust-analyzer 交给 rustaceanvim 启动，这里让 lspconfig / mason-lspconfig
  -- 只负责「安装」而不要「再启用」一个 rust-analyzer。
  -- （mason-lspconfig 会自动 enable 所有已安装的 server，不禁用的话 Rust 文件会挂两个 LSP）
  -- 这是 LazyVim 官方 lang.rust extra 的做法。
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        rust_analyzer = { enabled = false },
      },
    },
  },
}