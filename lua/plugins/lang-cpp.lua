-- C/C++ 配置：使用系统 clangd + 智能 clang-format 参数
return {

  -- 禁用 mason-lspconfig 对 clangd 的自动安装，因为使用系统 clangd
  {
    "williamboman/mason-lspconfig.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      -- 从自动安装列表中移除 clangd
      opts.ensure_installed = vim.tbl_filter(function(name)
        return name ~= "clangd"
      end, opts.ensure_installed)
    end,
  },

  -- 覆盖 clangd 的 LSP 配置
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          cmd = {
            "clangd",
            "--background-index",
            "--clang-tidy",
            "--header-insertion=never",
            "--completion-style=detailed",
            "--all-scopes-completion",
            "--cross-file-rename",
            "-j=4",
            "--exclude-dir=build",
            "--exclude-dir=.vscode",
          },
          filetypes = { "c", "cpp", "h", "hpp", "objc", "objcpp" },
          capabilities = {
            offsetEncoding = "utf-16",
          },
          init_options = {
            offsetEncoding = "utf-16",
          },
        },
      },
    },
  },

  -- 格式化配置：智能选择 clang-format 风格
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        c = { "clang_format" },
        cpp = { "clang_format" },
        h = { "clang_format" },
        hpp = { "clang_format" },
        cmake = { "cmake_format" },
      },
      formatters = {
        clang_format = {
          command = "clang-format",
          -- 动态参数：优先使用项目中的 .clang-format，否则使用内联默认风格
          args = function(self, ctx)
            -- 获取当前文件路径
            local filename = ctx.filename or (ctx.bufnr and vim.api.nvim_buf_get_name(ctx.bufnr))
            local dir = filename and vim.fs.dirname(filename) or vim.fn.getcwd()
            -- 从该目录向上查找 .clang-format
            local has_config = vim.fn.findfile(".clang-format", dir .. ";") ~= ""
            if has_config then
              return { "--style=file" }
            else
              -- 默认风格：LLVM + 4 空格缩进 + 120 列
              return { "--style={BasedOnStyle: LLVM, IndentWidth: 4, TabWidth: 4, UseTab: Never, ColumnLimit: 120}" }
            end
          end,
        },
      },
    },
  },
}