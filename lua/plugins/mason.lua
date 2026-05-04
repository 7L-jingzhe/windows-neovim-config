-- 统一管理 Mason 需要安装的工具（非 LSP 部分）
-- 注意：mason.nvim 的 ensure_installed 必须使用 Mason Registry 的真实包名
-- LSP 服务器统一交给 mason-lspconfig 管理，避免包名映射错误

return {
  -- 格式化器、调试器、linter 等独立工具
  {
    "williamboman/mason.nvim",
    opts = {
      ensure_installed = {
        -- 格式化器
        "stylua",               -- Lua
        "clang-format",         -- C/C++
        "prettier",             -- 前端通用
        "shfmt",                -- Shell
        -- linter
        "shellcheck",           -- Shell
        "eslint-lsp",           -- JS/TS linter (也可作为 LSP 使用)
        -- 调试器
        "codelldb",             -- C/C++/Rust 调试 (Windows)
        "debugpy",              -- Python 调试 (之前的 python-debug-adapter 是错误的)
        "java-debug-adapter",   -- Java 调试 (正确包名)
        "java-test",            -- Java 测试
      },
    },
  },

  -- LSP 服务器使用 mason-lspconfig 自动安装
  {
    "williamboman/mason-lspconfig.nvim",
    opts = {
      -- 这里使用 lspconfig 的标准名称，mason-lspconfig 会自动映射到正确的 Mason 包
      ensure_installed = {
        "lua_ls",        -- -> lua-language-server
        "jdtls",         -- -> jdtls
        "rust_analyzer", -- -> rust-analyzer
        "pyright",       -- -> pyright
        "clangd",        -- -> clangd
        "html",          -- -> html-lsp
        "cssls",         -- -> css-lsp
        "ts_ls",         -- -> typescript-language-server
        "volar",         -- -> vue-language-server (或 volar)
        "eslint",        -- -> eslint-lsp (如果希望作为 LSP 也安装)
      },
    },
  },
}