-- java开发，jdtls 配置

local function get_jdtls()
  -- 获取 Mason 注册表以访问下载的二进制文件
  local mason_registry = require("mason-registry")
  -- 在 Mason 注册表中查找 JDTLS 包
  local jdtls = mason_registry.get_package("jdtls")
  -- 查找 Mason 下载 JDTLS 二进制文件的目录的完整路径
  local jdtls_path = jdtls:get_install_path()
  -- 获取运行语言服务器的 jar 文件路径
  local launcher = vim.fn.glob(jdtls_path .. "/plugins/org.eclipse.equinox.launcher_*.jar")
  -- 声明我们正在使用的操作系统，Windows 使用 win，macOS 使用 mac
  local SYSTEM = "win"
  -- 获取特定操作系统的配置文件路径
  local config = jdtls_path .. "/config_" .. SYSTEM
  -- 获取 Lombok jar 文件的路径
  local lombok = jdtls_path .. "/lombok.jar"
  return launcher, config, lombok
end

local function get_bundles()
  -- 获取 Mason 注册表以访问下载的二进制文件
  local mason_registry = require("mason-registry")
  -- 在 Mason 注册表中查找 Java Debug Adapter 包
  local java_debug = mason_registry.get_package("java-debug-adapter")
  -- 获取 Mason 下载 Java Debug Adapter 二进制文件的目录的完整路径
  local java_debug_path = java_debug:get_install_path()

  local bundles = {
    vim.fn.glob(java_debug_path .. "/extension/server/com.microsoft.java.debug.plugin-*.jar", 1),
  }

  -- 在 Mason 注册表中查找 Java Test 包
  local java_test = mason_registry.get_package("java-test")
  -- 获取 Mason 下载 Java Test 二进制文件的目录的完整路径
  local java_test_path = java_test:get_install_path()
  -- 将所有用于在调试模式下运行测试的 Jar 添加到 bundles 列表中
  vim.list_extend(bundles, vim.split(vim.fn.glob(java_test_path .. "/extension/server/*.jar", 1), "\n"))

  return bundles
end

local function get_workspace()
  -- 获取操作系统的主目录
  local home = os.getenv("HOME")
  -- 声明一个用于存储项目信息的目录
  local workspace_path = home .. "/code/workspace/"
  -- 确定项目名称
  local project_name = vim.fn.fnamemodify(vim.fn.getcwd(), ":p:h:t")
  -- 通过拼接指定的工作区路径和项目名称创建工作区目录
  local workspace_dir = workspace_path .. project_name
  return workspace_dir
end

local function java_keymaps()
  -- 允许自己将 JdtCompile 作为 Vim 命令运行
  vim.cmd(
    "command! -buffer -nargs=? -complete=custom,v:lua.require'jdtls'._complete_compile JdtCompile lua require('jdtls').compile(<f-args>)"
  )
  -- 允许自己注册将 JdtUpdateConfig 作为 Vim 命令运行
  vim.cmd("command! -buffer JdtUpdateConfig lua require('jdtls').update_project_config()")
  -- 允许自己注册将 JdtBytecode 作为 Vim 命令运行
  vim.cmd("command! -buffer JdtBytecode lua require('jdtls').javap()")
  -- 允许自己注册将 JdtShell 作为 Vim 命令运行
  vim.cmd("command! -buffer JdtJshell lua require('jdtls').jshell()")

  -- 在普通模式下设置 <Space> + <Shift>J + o 的 Vim 动作用于组织导入
  vim.keymap.set(
    "n",
    "<leader>Jo",
    "<Cmd> lua require('jdtls').organize_imports()<CR>",
    { desc = "[J]ava [O]rganize Imports" }
  )
  -- 在普通模式下设置 <Space> + <Shift>J + v 的 Vim 动作用于将光标下的代码提取为变量
  vim.keymap.set(
    "n",
    "<leader>Jv",
    "<Cmd> lua require('jdtls').extract_variable()<CR>",
    { desc = "[J]ava Extract [V]ariable" }
  )
  -- 在可视模式下设置 <Space> + <Shift>J + v 的 Vim 动作用于将选中的代码提取为变量
  vim.keymap.set(
    "v",
    "<leader>Jv",
    "<Esc><Cmd> lua require('jdtls').extract_variable(true)<CR>",
    { desc = "[J]ava Extract [V]ariable" }
  )
  -- 在普通模式下设置 <Space> + <Shift>J + <Shift>C 的 Vim 动作用于将光标下的代码提取为静态变量
  vim.keymap.set(
    "n",
    "<leader>JC",
    "<Cmd> lua require('jdtls').extract_constant()<CR>",
    { desc = "[J]ava Extract [C]onstant" }
  )
  -- 在可视模式下设置 <Space> + <Shift>J + <Shift>C 的 Vim 动作用于将选中的代码提取为静态变量
  vim.keymap.set(
    "v",
    "<leader>JC",
    "<Esc><Cmd> lua require('jdtls').extract_constant(true)<CR>",
    { desc = "[J]ava Extract [C]onstant" }
  )
  -- 在普通模式下设置 <Space> + <Shift>J + t 的 Vim 动作用于运行当前光标下的测试方法
  vim.keymap.set(
    "n",
    "<leader>Jt",
    "<Cmd> lua require('jdtls').test_nearest_method()<CR>",
    { desc = "[J]ava [T]est Method" }
  )
  -- 在可视模式下设置 <Space> + <Shift>J + t 的 Vim 动作用于运行当前选中的测试方法
  vim.keymap.set(
    "v",
    "<leader>Jt",
    "<Esc><Cmd> lua require('jdtls').test_nearest_method(true)<CR>",
    { desc = "[J]ava [T]est Method" }
  )
  -- 在普通模式下设置 <Space> + <Shift>J + <Shift>T 的 Vim 动作用于运行整个测试套件（类）
  vim.keymap.set("n", "<leader>JT", "<Cmd> lua require('jdtls').test_class()<CR>", { desc = "[J]ava [T]est Class" })
  -- 在普通模式下设置 <Space> + <Shift>J + u 的 Vim 动作用于更新项目配置
  vim.keymap.set("n", "<leader>Ju", "<Cmd> JdtUpdateConfig<CR>", { desc = "[J]ava [U]pdate Config" })
end

local function setup_jdtls()
  -- 获取 jdtls 插件及其所有功能
  local jdtls = require("jdtls")

  -- 获取 jdtls jar、特定操作系统配置目录和 lombok jar 的路径
  local launcher, os_config, lombok = get_jdtls()

  -- 获取你指定的用于存放项目信息的路径
  local workspace_dir = get_workspace()

  -- 获取包含调试适配器和测试适配器 jar 的 bundles 列表
  local bundles = get_bundles()

  -- 通过查找这些特定标记确定项目的根目录
  local root_dir = jdtls.setup.find_root({ ".git", "mvnw", "gradlew", "pom.xml", "build.gradle" })

  -- 告知我们的 JDTLS 语言服务器它具备的功能
  local capabilities = {
    workspace = {
      configuration = true,
    },
    textDocument = {
      completion = {
        snippetSupport = false,
      },
    },
  }

  local lsp_capabilities = require("cmp_nvim_lsp").default_capabilities()

  for k, v in pairs(lsp_capabilities) do
    capabilities[k] = v
  end

  -- 获取 JDTLS 语言服务器的默认扩展客户端功能
  local extendedClientCapabilities = jdtls.extendedClientCapabilities
  -- 修改一个名为 resolveAdditionalTextEditsSupport 的属性并将其设置为 true
  extendedClientCapabilities.resolveAdditionalTextEditsSupport = true

  -- 设置启动 JDTLS 语言服务器 jar 的命令
  local cmd = {
    "java",
    "-Declipse.application=org.eclipse.jdt.ls.core.id1",
    "-Dosgi.bundles.defaultStartLevel=4",
    "-Declipse.product=org.eclipse.jdt.ls.core.product",
    "-Dlog.protocol=true",
    "-Dlog.level=ALL",
    "-Xmx1g",
    "--add-modules=ALL-SYSTEM",
    "--add-opens",
    "java.base/java.util=ALL-UNNAMED",
    "--add-opens",
    "java.base/java.lang=ALL-UNNAMED",
    "-javaagent:" .. lombok,
    "-jar",
    launcher,
    "-configuration",
    os_config,
    "-data",
    workspace_dir,
  }

  -- 配置 JDTLS 服务器中的设置
  local settings = {
    java = {
      -- 启用代码格式化
      format = {
        enabled = true,
        -- 使用 Google 风格指南进行代码格式化
        settings = {
          url = vim.fn.stdpath("config") .. "/lang_servers/intellij-java-google-style.xml",
          profile = "GoogleStyle",
        },
      },
      -- 启用从 eclipse 自动下载档案
      eclipse = {
        downloadSource = true,
      },
      -- 启用从 maven 自动下载档案
      maven = {
        downloadSources = true,
      },
      -- 启用方法签名帮助
      signatureHelp = {
        enabled = true,
      },
      -- 使用 javap 命令将字节码反编译回 java 代码时使用 fernflower 反编译器
      contentProvider = {
        preferred = "fernflower",
      },
      -- 设置在文件保存时自动组织包导入
      saveActions = {
        organizeImports = true,
      },
      -- 自定义补全选项
      completion = {
        -- 使用未导入的静态方法时，LSP 应如何排序可能导入静态方法的位置
        favoriteStaticMembers = {
          "org.hamcrest.MatcherAssert.assertThat",
          "org.hamcrest.Matchers.*",
          "org.hamcrest.CoreMatchers.*",
          "org.junit.jupiter.api.Assertions.*",
          "java.util.Objects.requireNonNull",
          "java.util.Objects.requireNonNullElse",
          "org.mockito.Mockito.*",
        },
        -- 尽量不要在代码操作窗口中建议从这些包导入
        filteredTypes = {
          "com.sun.*",
          "io.micrometer.shaded.*",
          "java.awt.*",
          "jdk.*",
          "sun.*",
        },
        -- 设置语言服务器组织导入的顺序
        importOrder = {
          "java",
          "jakarta",
          "javax",
          "com",
          "org",
        },
      },
      sources = {
        -- 从特定包中导入多少个类后，自动导入会将它们合并为一个单独的导入
        organizeImports = {
          starThreshold = 9999,
          staticThreshold = 9999,
        },
      },
      -- 不同的代码片段应该如何生成？
      codeGeneration = {
        -- 生成 toString 时使用 json 格式
        toString = {
          template = "${object.className}{${member.name()}=${member.value}, ${otherMembers}}",
        },
        -- 生成 hashCode 和 equals 方法时使用 java 7 的 objects 方法
        hashCodeEquals = {
          useJava7Objects = true,
        },
        -- 生成代码时使用代码块
        useBlocks = true,
      },
      -- 如果对项目的更改需要开发人员更新项目配置，在接受更改之前通知开发人员
      configuration = {
        updateBuildConfiguration = "interactive",
      },
      -- 在 lsp 中启用代码透镜
      referencesCodeLens = {
        enabled = true,
      },
      -- 启用参数名称的内嵌提示
      inlayHints = {
        parameterNames = {
          enabled = "all",
        },
      },
    },
  }

  -- 创建一个名为 init_options 的表，将包含调试和测试 jar 的 bundles 以及扩展的客户端功能传递给 JDTLS 的 start 或 attach 函数
  local init_options = {
    bundles = bundles,
    extendedClientCapabilities = extendedClientCapabilities,
  }

  -- 语言服务器附加后将运行的函数
  local on_attach = function(_, bufnr)
    -- 一旦服务器附加，映射 Java 特定的键映射
    java_keymaps()

    -- 设置 JDTLS 服务器的 java 调试适配器
    require("jdtls.dap").setup_dap()

    -- 查找应用程序的主方法，以便调试适配器能够成功启动应用程序
    -- 有时如果语言服务器为项目启动时间过长，这可能会随机失败，如果运行调试工具时出现 ClassDefNotFoundException，
    -- 尝试在应用程序的主类中运行调试工具，或者重启 neovim 实例
    -- 不幸的是，我还没有找到一种优雅的方法来确保这 100% 有效
    require("jdtls.dap").setup_dap_main_class_configs()
    -- 启用在 Neovim 中使用 jdtls 命令
    require("jdtls.setup").add_commands()
    -- 刷新代码透镜
    -- 代码透镜支持代码引用计数、实现计数等功能
    vim.lsp.codelens.refresh()

    -- 设置一个函数，每次保存 java 文件时自动运行以刷新代码透镜
    vim.api.nvim_create_autocmd("BufWritePost", {
      pattern = { "*.java" },
      callback = function()
        local _, _ = pcall(vim.lsp.codelens.refresh)
      end,
    })
  end

  -- 为 start 或 attach 函数创建配置表
  local config = {
    cmd = cmd,
    root_dir = root_dir,
    settings = settings,
    capabilities = capabilities,
    init_options = init_options,
    on_attach = on_attach,
  }

  -- 启动 JDTLS 服务器
  require("jdtls").start_or_attach(config)
end

return {
  setup_jdtls = setup_jdtls,
}
