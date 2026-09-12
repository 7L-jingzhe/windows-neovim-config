-- 统一管理 Mason 需要安装的工具（非 LSP 部分）
--
-- ⚠️ 这个文件的 opts 为什么写成函数？（这就是之前报错的根因和修复）
--   LazyVim 默认已经在 mason.nvim 的 ensure_installed 里放了 stylua / shfmt；
--   lazyvim.plugins.extras.lang.clangd 又通过 nvim-dap 的依赖给 mason.nvim 加了 codelldb。
--   而 lazy.nvim 合并多个 spec 的 opts 时（opts_extend = { "ensure_installed" }）
--   只是把列表首尾拼接，并不会去重。于是最终列表里 stylua / shfmt / codelldb 各出现两次：
--   第一个 install() 还没结束，第二个 install() 就直接断言失败：
--       .../mason-core/package/init.lua:124: Package is already installing.
--   表现就是启动时报 “Failed to run `config` for mason.nvim”，
--   调用链：nvim-treesitter 的 build → LazyVim.util.treesitter.ensure_treesitter_cli
--   → require("mason") → mason 的 config → mason-registry 刷新回调 → install()。
--   （codelldb 重复还会导致两个安装进程同时写同一个文件，报 “file is being used by another process”。）
--
--   所以下面用 opts 函数的形式：先追加自己需要的包，再对“最终合并结果”去重，
--   这样即使和 LazyVim 默认值重复、或者以后 LazyVim 又加了新默认值，也不会再触发该错误。
--
--   另一个坑：同一个包不要同时出现在 mason.nvim 和 mason-lspconfig 里
--   （例如 eslint-lsp —— mason-lspconfig 的 "eslint" 装的就是它），
--   否则两个插件会并发安装同一个包，同样会抛 "Package is already installing."。
--   LSP 服务器统一交给下面 mason-lspconfig 管理。

return {
  -- 格式化器、调试器、linter 等独立工具
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        -- 格式化器
        "stylua", -- Lua（LazyVim 默认已包含，重复没关系，下面会去重）
        "clang-format", -- C/C++
        "prettier", -- 前端通用
        "shfmt", -- Shell（LazyVim 默认已包含，重复没关系）
        -- linter
        "shellcheck", -- Shell
        -- CMake 格式化：lang-cpp.lua 里 conform 用的 cmake_format 就是它提供的 cmake-format
        "cmakelang",
        -- 调试器（codelldb 也由 extras.lang.clangd 添加，重复没关系）
        "codelldb", -- C/C++/Rust 调试 (Windows)
        "debugpy", -- Python 调试
        "java-debug-adapter", -- Java 调试
        "java-test", -- Java 测试
      })

      -- 去重（保持原有顺序），避免 mason 抛 "Package is already installing."
      local seen, list = {}, {}
      for _, name in ipairs(opts.ensure_installed) do
        if not seen[name] then
          seen[name] = true
          list[#list + 1] = name
        end
      end
      opts.ensure_installed = list
      return opts
    end,
  },

  -- LSP 服务器使用 mason-lspconfig 自动安装
  {
    "mason-org/mason-lspconfig.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        -- 这里使用 lspconfig 的标准名称，mason-lspconfig 会自动映射到正确的 Mason 包
        "lua_ls", -- -> lua-language-server
        "jdtls", -- -> jdtls
        "rust_analyzer", -- -> rust-analyzer
        "pyright", -- -> pyright
        -- clangd 故意不放这里：C/C++ 直接用本机 LLVM 自带的 clangd（见 lang-cpp.lua）。
        -- 它的 mason 包是 50MB+ 的大包，从 GitHub 下载常被中断，会一直报
        -- "[mason-lspconfig.nvim] failed to install clangd"
        "html", -- -> html-lsp
        "cssls", -- -> css-lsp
        "ts_ls", -- -> typescript-language-server
        "vue_ls", -- -> vue-language-server（旧名 volar 已废弃，写 volar 会提示“不是有效条目”）
        "eslint", -- -> eslint-lsp（所以 mason.nvim 那边不用再单独列 eslint-lsp）
      })

      -- 去重（保持原有顺序）
      local seen, list = {}, {}
      for _, name in ipairs(opts.ensure_installed) do
        if not seen[name] then
          seen[name] = true
          list[#list + 1] = name
        end
      end
      opts.ensure_installed = list
      return opts
    end,
  },
}
