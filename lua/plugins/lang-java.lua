-- Java 开发配置 (JDTLS + 调试 + 键映射)
-- 依赖 Mason 安装 jdtls, java-debug-adapter, java-test

return {
  {
    "mfussenegger/nvim-jdtls",
    dependencies = {
      "mfussenegger/nvim-dap",
    },
    ft = "java",  -- 仅对 Java 文件加载
    config = function()
      -- 已经提示过的包，避免每次打开 Java 文件都刷屏
      local notified = {}

      --- 安全获取 mason 包：没安装时只提示一次并返回 nil，而不是抛错
      ---@param name string
      local function mason_pkg(name)
        local ok, registry = pcall(require, "mason-registry")
        if not ok then
          return nil
        end
        local found, pkg = pcall(registry.get_package, name)
        if not found or not pkg:is_installed() then
          if not notified[name] then
            notified[name] = true
            vim.notify(
              ("Mason 包 %s 还没有安装，相关功能暂时不可用；可以在 :Mason 里手动安装，或等自动安装跑完。"):format(name),
              vim.log.levels.WARN
            )
          end
          return nil
        end
        return pkg
      end

      -- 获取 jdtls 路径的辅助函数
      local function get_jdtls_paths()
        local jdtls_pkg = mason_pkg("jdtls")
        if not jdtls_pkg then
          return
        end
        local jdtls_path = jdtls_pkg:get_install_path()
        local launcher = vim.fn.glob(jdtls_path .. "/plugins/org.eclipse.equinox.launcher_*.jar")
        if launcher == "" then
          vim.notify("jdtls 目录里找不到 launcher jar，建议在 :Mason 里重装 jdtls。", vim.log.levels.ERROR)
          return
        end

        -- 平台：Windows 用 win，macOS 用 mac，其他用 linux
        local system = "linux"
        if vim.fn.has("win32") == 1 then
          system = "win"
        elseif vim.fn.has("mac") == 1 then
          system = "mac"
        end

        local lombok = jdtls_path .. "/lombok.jar"
        if (vim.uv or vim.loop).fs_stat(lombok) == nil then
          lombok = nil -- 包里没有 lombok.jar 就不要加 -javaagent
        end
        return launcher, jdtls_path .. "/config_" .. system, lombok
      end

      -- 获取调试和测试 bundles（java-debug-adapter / java-test 没装也能用，只是没有调试/测试支持）
      local function get_bundles()
        local bundles = {}
        local java_debug = mason_pkg("java-debug-adapter")
        if java_debug then
          local plugin = vim.fn.glob(java_debug:get_install_path() .. "/extension/server/com.microsoft.java.debug.plugin-*.jar", 1)
          if plugin ~= "" then
            bundles[#bundles + 1] = plugin
          end
        end
        local java_test = mason_pkg("java-test")
        if java_test then
          local jars = vim.fn.glob(java_test:get_install_path() .. "/extension/server/*.jar", 1)
          for _, jar in ipairs(vim.split(jars, "\n")) do
            if jar ~= "" then
              bundles[#bundles + 1] = jar
            end
          end
        end
        return bundles
      end

      -- 设置 Java 相关的键映射（仅对该 buffer）
      local function java_keymaps(bufnr)
        local opts = { buffer = bufnr, silent = true }
        vim.keymap.set("n", "<leader>Jo", "<Cmd>lua require('jdtls').organize_imports()<CR>", opts)
        vim.keymap.set("n", "<leader>Jv", "<Cmd>lua require('jdtls').extract_variable()<CR>", opts)
        vim.keymap.set("v", "<leader>Jv", "<Esc><Cmd>lua require('jdtls').extract_variable(true)<CR>", opts)
        vim.keymap.set("n", "<leader>JC", "<Cmd>lua require('jdtls').extract_constant()<CR>", opts)
        vim.keymap.set("v", "<leader>JC", "<Esc><Cmd>lua require('jdtls').extract_constant(true)<CR>", opts)
        vim.keymap.set("n", "<leader>Jt", "<Cmd>lua require('jdtls').test_nearest_method()<CR>", opts)
        vim.keymap.set("v", "<leader>Jt", "<Esc><Cmd>lua require('jdtls').test_nearest_method(true)<CR>", opts)
        vim.keymap.set("n", "<leader>JT", "<Cmd>lua require('jdtls').test_class()<CR>", opts)
        vim.keymap.set("n", "<leader>Ju", "<Cmd>JdtUpdateConfig<CR>", opts)
        -- 自定义命令
        vim.cmd("command! -buffer JdtCompile lua require('jdtls').compile('full')")
        vim.cmd("command! -buffer JdtUpdateConfig lua require('jdtls').update_project_config()")
      end

      -- 主配置
      if vim.fn.executable("java") == 0 then
        vim.notify("PATH 里找不到 java，jdtls 需要 JDK 21+ 才能启动。请先安装 JDK 并把 java 加入 PATH。", vim.log.levels.WARN)
        return
      end

      local launcher, os_config, lombok = get_jdtls_paths()
      if not launcher then
        return -- get_jdtls_paths 里已经提示过了
      end

      local jdtls = require("jdtls")
      -- Windows 上 os.getenv("HOME") 通常是 nil，直接拼字符串会报错，这里改用系统的家目录
      local home = (vim.uv or vim.loop).os_homedir() or vim.env.USERPROFILE or vim.fn.stdpath("data")
      local workspace_dir = home .. "/code/workspace/" .. vim.fn.fnamemodify(vim.fn.getcwd(), ":p:h:t")
      local bundles = get_bundles()
      local root_dir = jdtls.setup.find_root({ ".git", "mvnw", "gradlew", "pom.xml", "build.gradle" })

      -- LSP capabilities
      local capabilities = vim.lsp.protocol.make_client_capabilities()
      capabilities.workspace.configuration = true
      capabilities.textDocument.completion.snippetSupport = false

      local extendedClientCapabilities = jdtls.extendedClientCapabilities
      extendedClientCapabilities.resolveAdditionalTextEditsSupport = true

      local cmd = {
        "java",
        "-Declipse.application=org.eclipse.jdt.ls.core.id1",
        "-Dosgi.bundles.defaultStartLevel=4",
        "-Declipse.product=org.eclipse.jdt.ls.core.product",
        "-Dlog.protocol=true",
        "-Dlog.level=ALL",
        "-Xmx1g",
        "--add-modules=ALL-SYSTEM",
        "--add-opens", "java.base/java.util=ALL-UNNAMED",
        "--add-opens", "java.base/java.lang=ALL-UNNAMED",
      }
      -- lombok.jar 存在时才加 -javaagent，否则 java 会因为找不到 jar 直接启动失败
      if lombok then
        table.insert(cmd, "-javaagent:" .. lombok)
      end
      vim.list_extend(cmd, { "-jar", launcher, "-configuration", os_config, "-data", workspace_dir })

      -- 只有这个格式化配置文件真的存在时才启用 GoogleStyle，
      -- 否则 jdtls 会因为读不到文件在日志里疯狂报错
      local format_url = vim.fn.stdpath("config") .. "/lang_servers/intellij-java-google-style.xml"
      local format_settings = (vim.uv or vim.loop).fs_stat(format_url)
          and { url = format_url, profile = "GoogleStyle" }
        or nil

      local settings = {
        java = {
          format = {
            enabled = true,
            settings = format_settings,
          },
          eclipse = { downloadSource = true },
          maven = { downloadSources = true },
          signatureHelp = { enabled = true },
          contentProvider = { preferred = "fernflower" },
          saveActions = { organizeImports = true },
          completion = {
            favoriteStaticMembers = {
              "org.hamcrest.MatcherAssert.assertThat",
              "org.hamcrest.Matchers.*",
              "org.junit.jupiter.api.Assertions.*",
              "java.util.Objects.requireNonNull",
              "org.mockito.Mockito.*",
            },
            filteredTypes = { "com.sun.*", "io.micrometer.shaded.*", "java.awt.*", "jdk.*", "sun.*" },
            importOrder = { "java", "jakarta", "javax", "com", "org" },
          },
          sources = {
            organizeImports = { starThreshold = 9999, staticThreshold = 9999 },
          },
          codeGeneration = {
            toString = { template = "${object.className}{${member.name()}=${member.value}, ${otherMembers}}" },
            hashCodeEquals = { useJava7Objects = true },
            useBlocks = true,
          },
          configuration = { updateBuildConfiguration = "interactive" },
          referencesCodeLens = { enabled = true },
          inlayHints = { parameterNames = { enabled = "all" } },
        },
      }

      local on_attach = function(client, bufnr)
        java_keymaps(bufnr)
        -- java-debug-adapter 没装时 setup_dap 可能直接报错，包一层 pcall，别影响 LSP 挂载
        pcall(function()
          require("jdtls.dap").setup_dap()
          require("jdtls.dap").setup_dap_main_class_configs()
        end)
        require("jdtls.setup").add_commands()
        vim.lsp.codelens.refresh()
        vim.api.nvim_create_autocmd("BufWritePost", {
          pattern = "*.java",
          callback = function()
            pcall(vim.lsp.codelens.refresh)
          end,
        })
      end

      jdtls.start_or_attach({
        cmd = cmd,
        root_dir = root_dir,
        settings = settings,
        capabilities = capabilities,
        init_options = {
          bundles = bundles,
          extendedClientCapabilities = extendedClientCapabilities,
        },
        on_attach = on_attach,
      })
    end,
  },

  -- 关键：jdtls 由上面的 nvim-jdtls 启动，这里要让 lspconfig / mason-lspconfig
  -- 只负责「安装」而不是「再启动一个」jdtls，否则同一个 Java 文件会挂上两个 jdtls
  -- （重复的补全/诊断、两个 workspace）。这是 LazyVim 官方 lang.java extra 的做法。
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        jdtls = {}, -- 交给 mason 安装
      },
      setup = {
        jdtls = function()
          return true -- 返回 true = 不要自动 enable，避免和 nvim-jdtls 重复
        end,
      },
    },
  },
}