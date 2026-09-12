-- 配置AI编程工具
return {
  {
    "yetone/avante.nvim",
    event = "VeryLazy",
    lazy = false,
    version = false, -- 设置为true以始终获取最新更改
    opts = {
      provider = "deepseek",
      providers = {
        deepseek = {
          __inherited_from = "openai",
          api_key_name = "DEEPSEEK_API_KEY",
          endpoint = "https://api.deepseek.com",
          model = "deepseek-chat", -- 官方已下线 deepseek-coder；可选 deepseek-chat / deepseek-reasoner
          max_tokens = 8192,
        },
      },
    },
    -- Windows 上一般没有 make，而且 avante 自带的 Makefile 只支持 Linux/macOS（UNAME 判断会直接 error），
    -- 所以这里用仓库里的 PowerShell 脚本下载预编译原生库（libAvante*.dll）。
    -- 否则 :Lazy 里会持续报 build 失败，avante 的 tokenizer / repo-map 等功能也不可用。
    build = vim.fn.has("win32") == 1
        and "powershell -ExecutionPolicy Bypass -File Build.ps1 -BuildFromSource false"
      or "make",
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
      "stevearc/dressing.nvim",
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
      --- 以下依赖项是可选的
      "nvim-tree/nvim-web-devicons", -- 或 echasnovski/mini.icons
      "zbirenbaum/copilot.lua", -- 适用于 providers='copilot'
      {
        -- 支持图片粘贴
        "HakonHarnes/img-clip.nvim",
        event = "VeryLazy",
        opts = {
          -- 推荐设置
          default = {
            embed_image_as_base64 = false,
            prompt_for_file_name = false,
            drag_and_drop = {
              insert_mode = true,
            },
            -- Windows用户必填
            use_absolute_path = true,
          },
        },
      },
      {
        -- 如果 lazy=true，请确保正确设置
        "MeanderingProgrammer/render-markdown.nvim",
        opts = {
          file_types = { "markdown", "Avante" },
        },
        ft = { "markdown", "Avante" },
      },
    },
  },
}
