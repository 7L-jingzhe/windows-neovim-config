-- C/C++ 配置：直接使用本机 LLVM 自带的 clangd / clang-format（智能格式化参数）
--
-- 为什么不再让 mason 装 clangd：
--   clangd 的 mason 包是 50MB+ 的大包，从 GitHub 下载经常在中途被中断，于是每次打开
--   C 文件都报 "[mason-lspconfig.nvim] failed to install clangd"（mason.log 里就是
--   反复的 "Installation was aborted"）。本机 scoop 装的 LLVM 里已经有完整的
--   clangd / clang-format / clang-tidy，直接用它们更稳，也不再需要下载。
--   （mason.nvim 的 clangd 已经从这个列表里移除：见 lua/plugins/mason.lua）

--- scoop 根目录候选（尽量多找几个来源，避免某一种推断失败就全盘找不到）：
---   $SCOOP 环境变量 / PATH 里所有 "...\shims" 目录的上一级 /
---   exepath 出来的 scoop shim 或 apps/<app>/<ver>/bin 结构 / ~/scoop
local function scoop_roots()
  local roots, seen = {}, {}
  local function add(path)
    if not path or path == "" then
      return
    end
    local norm = path:gsub("\\", "/"):gsub("/+$", "")
    if norm ~= "" and not seen[norm:lower()] then
      seen[norm:lower()] = true
      roots[#roots + 1] = norm
    end
  end

  add(vim.env.SCOOP)

  -- PATH 里形如 <scoop>\shims 或 <scoop>/apps/<app>/<ver>/bin 的条目
  for _, entry in ipairs(vim.split(vim.env.PATH or "", ";")) do
    local e = entry:gsub("\\", "/"):gsub("/+$", "")
    local lower = e:lower()
    if lower:match("/shims$") then
      add(e:sub(1, #e - 6))
    else
      local i = lower:find("/apps/", 1, true)
      if i then
        add(e:sub(1, i - 1))
      end
    end
  end

  -- 从常见命令反推：<scoop>\shims\x.exe 或 <scoop>/apps/<app>/<ver>/bin/x.exe
  for _, exe in ipairs({ "nvim", "cmake", "uv", "7z", "ffmpeg", "cpack" }) do
    local path = vim.fn.exepath(exe)
    if path ~= "" then
      local dir = vim.fn.fnamemodify(path, ":h"):gsub("\\", "/")
      local lower = dir:lower()
      if lower:match("/shims$") then
        add(dir:sub(1, #dir - 6))
      else
        local i = lower:find("/apps/", 1, true)
        if i and lower:match("/bin$") then
          add(dir:sub(1, i - 1))
        end
      end
    end
  end

  local home = (vim.uv or vim.loop).os_homedir()
  if home then
    add(home .. "/scoop")
  end
  return roots
end

--- 找一个可用的 LLVM 工具：PATH → 与 clang 同目录 → scoop 的 llvm → 默认安装路径
--- @param name string
local function find_tool(name)
  local exe = vim.fn.exepath(name)
  if exe ~= "" then
    return exe
  end

  local candidates = {}
  local clang = vim.fn.exepath("clang")
  if clang ~= "" then
    candidates[#candidates + 1] = vim.fn.fnamemodify(clang, ":h") .. "/" .. name .. ".exe"
  end
  -- scoop 布局：<scoop>/apps/llvm/<version>/bin/<name>.exe
  for _, root in ipairs(scoop_roots()) do
    local pattern = root:gsub("\\", "/") .. "/apps/llvm/*/bin/" .. name .. ".exe"
    for _, path in ipairs(vim.split(vim.fn.glob(pattern), "\n")) do
      candidates[#candidates + 1] = path
    end
  end
  candidates[#candidates + 1] = "C:/Program Files/LLVM/bin/" .. name .. ".exe"

  for _, path in ipairs(candidates) do
    if path ~= "" and vim.fn.executable(path) == 1 then
      return path
    end
  end
  return name -- 兜底：交给 PATH
end

local clangd = find_tool("clangd")

--- clangd 同目录（也就是 LLVM 的 bin）里的工具优先，其次 PATH
--- @param name string
local function llvm_tool(name)
  if clangd ~= "clangd" then
    local path = vim.fn.fnamemodify(clangd, ":h") .. "/" .. name .. ".exe"
    if vim.fn.executable(path) == 1 then
      return path
    end
  end
  return find_tool(name)
end

local clang_format = llvm_tool("clang-format")

--- 找 MinGW(gcc) 的安装目录（里面同时有 C 头文件和 C++ 的 libstdc++）
local function gcc_root()
  local function valid(dir)
    if dir and dir ~= "" and vim.fn.isdirectory(dir .. "/x86_64-w64-mingw32/include") == 1 then
      return dir:gsub("\\", "/")
    end
  end

  -- 1) PATH 上的 gcc：<...>/gcc/<ver>/bin/gcc.exe
  local gcc = vim.fn.exepath("gcc")
  if gcc ~= "" then
    local ok = valid(vim.fn.fnamemodify(gcc, ":h:h"))
    if ok then
      return ok
    end
  end

  -- 2) scoop：<scoop>/apps/gcc/<ver>
  for _, root in ipairs(scoop_roots()) do
    local pattern = root:gsub("\\", "/") .. "/apps/gcc/*"
    local matches = vim.split(vim.fn.glob(pattern), "\n")
    -- glob 结果是按字母序，取最后一个（版本号最大的那个）
    for i = #matches, 1, -1 do
      local ok = valid(matches[i])
      if ok then
        return ok
      end
    end
  end
end

--- 从 gcc 目录推出 C / C++ 要加的头文件目录
local gcc = gcc_root()
local c_includes, cxx_includes = {}, {}
if gcc then
  if vim.fn.isdirectory(gcc .. "/x86_64-w64-mingw32/include") == 1 then
    c_includes[#c_includes + 1] = gcc .. "/x86_64-w64-mingw32/include"
  end
  local cxx_versions = vim.split(vim.fn.glob(gcc .. "/include/c++/*"), "\n")
  for _, dir in ipairs(cxx_versions) do
    if dir ~= "" and vim.fn.isdirectory(dir) == 1 then
      dir = dir:gsub("\\", "/")
      cxx_includes[#cxx_includes + 1] = dir
      if vim.fn.isdirectory(dir .. "/x86_64-w64-mingw32") == 1 then
        cxx_includes[#cxx_includes + 1] = dir .. "/x86_64-w64-mingw32"
      end
      if vim.fn.isdirectory(dir .. "/backward") == 1 then
        cxx_includes[#cxx_includes + 1] = dir .. "/backward"
      end
      -- 只取第一个（版本号最大的）
      break
    end
  end
end

--- clangd 的兜底编译参数（只作用于"没有 compile_commands.json 覆盖"的文件）：
---   clangd 在 Windows 上默认用 MSVC 目标，并且把 .h 当 C++ 解析，于是会误报：
---     C：'stdlib.h' file not found / malloc、NULL 未声明 / kernel_list.h 里 new 被当关键字
---     C++：'iostream' file not found（缺 libstdc++ 头文件路径）
---   所以这里按语言准备两套参数：C 用 -xc，C++ 不用（并额外加 libstdc++ 目录）。
---   有 compile_commands.json 的项目会直接用它，这些兜底参数不生效，因此是安全的兜底。
--- C：显式 -xc，这样 .h 也按 C 解析（否则 kernel_list.h 里的 new 会被当成 C++ 关键字）
local c_flags = { "-xc", "-std=gnu11", "--target=x86_64-w64-windows-gnu" }
for _, dir in ipairs(c_includes) do
  vim.list_extend(c_flags, { "-isystem", dir })
end

--- C++：不写 -x（按扩展名就是 C++）。
--- 目录顺序很关键：libstdc++ 的 cstdlib 第 83 行用的是
---     #include_next <stdlib.h>
--- 即"从当前文件所在目录之后再往后找"，所以 C 头文件目录必须排在 libstdc++ 目录【之后】，
--- 否则就会报 "In included file: 'stdlib.h' file not found"（cstdlib:83 就是这里）。
local cpp_flags = { "--target=x86_64-w64-windows-gnu" }
for _, dir in ipairs(cxx_includes) do
  vim.list_extend(cpp_flags, { "-isystem", dir })
end
for _, dir in ipairs(c_includes) do
  vim.list_extend(cpp_flags, { "-isystem", dir })
end

--- 排查用：:ClangdFlags 打印实际算出来的路径和兜底参数
vim.api.nvim_create_user_command("ClangdFlags", function()
  vim.notify(
    table.concat({
      "clangd  : " .. clangd,
      "clangfmt: " .. clang_format,
      "gcc     : " .. tostring(gcc),
      "C   : " .. table.concat(c_flags, " "),
      "C++ : " .. table.concat(cpp_flags, " "),
    }, "\n"),
    vim.log.levels.INFO
  )
end, { desc = "Show clangd fallback flags / resolved paths" })

--- 两个客户端共用的 clangd 命令行
local clangd_cmd = {
  clangd,
  "--background-index",
  "--clang-tidy",
  "--header-insertion=never",
  "--completion-style=detailed",
  "--all-scopes-completion",
  "-j=4",
}

--- clangd 客户端共用的项目根标记
local root_markers = {
  "compile_commands.json",
  "compile_flags.txt",
  ".clangd",
  "Makefile",
  "CMakeLists.txt",
  "configure.ac",
  "meson.build",
  "build.ninja",
  ".git",
}

if clangd == "clangd" then
  vim.schedule(function()
    vim.notify(
      "没找到 clangd（PATH 和 scoop 的 llvm 里都没有），C/C++ 的 LSP 不会启动。\n"
        .. "可以执行：scoop install llvm，或把 LLVM 的 bin 目录加入 PATH。",
      vim.log.levels.WARN
    )
  end)
end

return {

  -- C++ 用的 clangd（下面还注册了一个只负责 C 文件的 clangd_c）
  {
    "neovim/nvim-lspconfig",
    init = function()
      -- C 文件（.c 和 .h，见 config/options.lua 里的 vim.g.c_syntax_for_h）单独一个客户端：
      -- C 必须显式 -xc，否则 .h 会被 clangd 当 C++ 解析（kernel_list.h 里的 new 就会报错）；
      -- C++ 则不能带 -xc，否则 using / cout 这些会被当成 C 报错。
      vim.lsp.config("clangd_c", {
        cmd = clangd_cmd,
        filetypes = { "c" },
        root_markers = root_markers,
        capabilities = { offsetEncoding = "utf-16" },
        on_attach = function(_, bufnr)
          vim.keymap.set(
            "n",
            "<leader>ch",
            "<cmd>LspClangdSwitchSourceHeader<cr>",
            { buffer = bufnr, desc = "Switch Source/Header (C/C++)" }
          )
        end,
        init_options = {
          offsetEncoding = "utf-16",
          fallbackFlags = c_flags,
        },
      })
      vim.lsp.enable("clangd_c")
    end,
    opts = {
      servers = {
        -- 注意：clangd 遇到不认识的命令行参数会直接打印错误并 exit 1
        -- （Neovim 就报 "Client clangd quit with exit code 1"），
        -- 所以命令行只保留 clangd 真正支持的参数：
        --   --exclude-dir=...    是 clang-tidy 风格的参数，clangd 没有 → 之前就是它导致崩溃
        --   --cross-file-rename  新版本已废弃（默认开启），写了只会打印 obsolete
        clangd = {
          -- 只让 lspconfig 用下面这份 clangd，不要 mason 再去下载/安装
          mason = false,
          cmd = clangd_cmd,
          -- C++ 的文件类型；C 交给上面的 clangd_c
          filetypes = { "cpp", "cuda", "objc", "objcpp" },
          root_markers = root_markers,
          capabilities = {
            offsetEncoding = "utf-16",
          },
          init_options = {
            offsetEncoding = "utf-16",
            -- clangd 的 LSP 扩展：给没有被编译数据库覆盖的文件用这些兜底参数
            -- （这样就不需要在项目里放 .clangd 配置文件了）
            fallbackFlags = cpp_flags,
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
          -- 用 LLVM 自带的 clang-format.exe（真实 exe，避免走 mason 的 .cmd 包装）
          command = clang_format,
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
              -- return { "--style={BasedOnStyle: LLVM, IndentWidth: 4, TabWidth: 4, UseTab: Never, ColumnLimit: 120}" }
              return { "--style={BasedOnStyle: LLVM, IndentWidth: 4, TabWidth: 4, UseTab: Never, ColumnLimit: 120 , AlignEscapedNewlines: DontAlign}" }
            end
          end,
        },
      },
    },
  },
}

