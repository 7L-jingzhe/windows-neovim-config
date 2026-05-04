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
      -- 获取 jdtls 路径的辅助函数
      local function get_jdtls_paths()
        local mason_registry = require("mason-registry")
        local jdtls = mason_registry.get_package("jdtls")
        local jdtls_path = jdtls:get_install_path()
        local launcher = vim.fn.glob(jdtls_path .. "/plugins/org.eclipse.equinox.launcher_*.jar")
        local system = "win"  -- Windows 使用 win, macOS 使用 mac
        local config_dir = jdtls_path .. "/config_" .. system
        local lombok = jdtls_path .. "/lombok.jar"
        return launcher, config_dir, lombok
      end

      -- 获取调试和测试 bundles
      local function get_bundles()
        local mason_registry = require("mason-registry")
        local java_debug = mason_registry.get_package("java-debug-adapter")
        local java_debug_path = java_debug:get_install_path()
        local bundles = {
          vim.fn.glob(java_debug_path .. "/extension/server/com.microsoft.java.debug.plugin-*.jar", 1),
        }
        local java_test = mason_registry.get_package("java-test")
        local java_test_path = java_test:get_install_path()
        vim.list_extend(bundles, vim.split(vim.fn.glob(java_test_path .. "/extension/server/*.jar", 1), "\n"))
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
      local jdtls = require("jdtls")
      local launcher, os_config, lombok = get_jdtls_paths()
      local workspace_dir = os.getenv("HOME") .. "/code/workspace/" .. vim.fn.fnamemodify(vim.fn.getcwd(), ":p:h:t")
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
        "-javaagent:" .. lombok,
        "-jar", launcher,
        "-configuration", os_config,
        "-data", workspace_dir,
      }

      local settings = {
        java = {
          format = {
            enabled = true,
            settings = {
              url = vim.fn.stdpath("config") .. "/lang_servers/intellij-java-google-style.xml",
              profile = "GoogleStyle",
            },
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
        require("jdtls.dap").setup_dap()
        require("jdtls.dap").setup_dap_main_class_configs()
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
}