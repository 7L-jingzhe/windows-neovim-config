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
local clang = llvm_tool("clang")

--- 找 MinGW(gcc) 的安装目录（里面同时有 C 头文件和 C++ 的 libstdc++）
---
--- 注意：有的 MinGW 包只带 C 头文件（没有 include/c++ 里的 libstdc++），比如本机的
--- scoop `mingw`；而 `gcc` 那个包是完整的。所以这里优先挑“C + C++ 都齐”的工具链，
--- 都找不到时才退回到只有 C 的那个（至少 C 代码还能正常解析）。
local function gcc_root()
  --- @param dir string?
  --- @param need_cxx boolean
  --- @return string?
  local function valid(dir, need_cxx)
    if not dir or dir == "" then
      return nil
    end
    dir = dir:gsub("\\", "/")
    if vim.fn.isdirectory(dir .. "/x86_64-w64-mingw32/include") == 0 then
      return nil
    end
    if need_cxx and #vim.fn.glob(dir .. "/include/c++/*", false, true) == 0 then
      return nil
    end
    return dir
  end

  --- 候选目录：PATH 上的 gcc → scoop 的 apps/gcc/* → scoop 的 apps/mingw/*
  local candidates = {}
  local gcc = vim.fn.exepath("gcc")
  if gcc ~= "" then
    candidates[#candidates + 1] = vim.fn.fnamemodify(gcc, ":h:h")
  end
  for _, app in ipairs({ "gcc", "mingw" }) do
    for _, root in ipairs(scoop_roots()) do
      local pattern = root .. "/apps/" .. app .. "/*"
      local matches = vim.split(vim.fn.glob(pattern), "\n")
      -- glob 结果是按字母序，先取最后一个（版本号最大的那个）
      for i = #matches, 1, -1 do
        candidates[#candidates + 1] = matches[i]
      end
    end
  end

  for _, dir in ipairs(candidates) do
    local ok = valid(dir, true)
    if ok then
      return ok
    end
  end
  for _, dir in ipairs(candidates) do
    local ok = valid(dir, false)
    if ok then
      return ok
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

--- clangd 专用的 POSIX 头文件 shim（目录见 clangd-include/README.md）：
---   Windows 上根本没有 arpa/inet.h / netinet/in.h / sys/socket.h，写 Linux 网络程序时
---   clangd 会满屏 'xxx.h' file not found。这里用 Winsock2 顶上，只给 clangd 用，
---   真实编译（gcc/cmake）不会读到它。
local shim_dir = vim.fn.stdpath("config") .. "/clangd-include"
if vim.fn.isdirectory(shim_dir) == 0 then
  shim_dir = nil
end

--- clangd 的兜底编译参数（只作用于"没有 compile_commands.json 覆盖"的文件）：
---   clangd 在 Windows 上默认用 MSVC 目标，并且把 .h 当 C++ 解析，于是会误报：
---     C：'stdlib.h' file not found / malloc、NULL 未声明 / kernel_list.h 里 new 被当关键字
---     C++：'iostream' file not found（缺 libstdc++ 头文件路径）
---   所以这里按语言准备两套参数：C 用 -xc，C++ 不用（并额外加 libstdc++ 目录）。
---   有 compile_commands.json 的项目，这些参数会在 clangd_db 里被"追加"到数据库命令末尾
---   （编译数据库本身依然优先，详见 lua/config/clangd_db.lua）。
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

--- POSIX 头文件 shim 放最后：-idirafter 只在系统目录都找不到时才用它，
--- 不会抢掉 MinGW / libstdc++ 里真实存在的头文件。
--- 另外 -include 一个只做声明的兼容头（bzero / bcopy 这类 glibc 独有函数）。
local compat_header = shim_dir and (shim_dir .. "/clangd-compat.h")
if shim_dir then
  vim.list_extend(c_flags, { "-idirafter", shim_dir })
  vim.list_extend(cpp_flags, { "-idirafter", shim_dir })
end
if compat_header and vim.fn.filereadable(compat_header) == 1 then
  vim.list_extend(c_flags, { "-include", compat_header })
  vim.list_extend(cpp_flags, { "-include", compat_header })
else
  compat_header = nil
end

--- clangd 客户端共用的项目根标记（找不到编译数据库时的兜底）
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

--- 项目根目录：优先“最近的、带编译数据库的目录”。
---   lib/ 这类子目录自带 CMakeLists.txt，如果只用 root_markers，根会被识别成 lib/，
---   于是找不到项目根 build/ 里的 compile_commands.json（clangd 就退回原始 /mnt 路径，
---   表现为 lib/a.c 里 'head.h' file not found）。
--- 找不到编译数据库时才退回普通标记。
--- @param bufnr integer
--- @param on_dir fun(root?: string)
local function find_root(bufnr, on_dir)
  local name = vim.api.nvim_buf_get_name(bufnr)
  local dir = name ~= "" and vim.fs.dirname(name) or nil
  for _ = 1, 20 do
    if not dir or dir == "" then
      break
    end
    if
      vim.fn.filereadable(dir .. "/compile_commands.json") == 1
      or vim.fn.filereadable(dir .. "/build/compile_commands.json") == 1
    then
      return on_dir(dir)
    end
    local parent = vim.fs.dirname(dir)
    if not parent or parent == dir then
      break
    end
    dir = parent
  end
  local fallback = vim.fs.root(bufnr, root_markers)
  if fallback then
    on_dir(fallback)
  end
end

--- 给命令/排查用：取某个 buffer 的项目根
--- @param bufnr integer
--- @return string?
local function root_for(bufnr)
  local found
  find_root(bufnr, function(root)
    found = root
  end)
  return found
end

--- 编译数据库桥接（实现见 lua/config/clangd_db.lua）：
---   WSL 里 cmake 生成的 compile_commands.json 全是 /mnt/d/... 这种 Linux 路径，
---   clangd 读到后会把它当权威配置（编译数据库优先于 fallbackFlags），于是出现
---   "-I/mnt/d/... 不存在 → 项目自己的头文件反而找不到" 的问题。
---
---   这里在启动 clangd 之前：
---     1. 把 /mnt/<盘符>/... 翻译成 Windows 路径，把 /usr/bin/cc 换成真实的 clang；
---     2. Linux 项目用从 WSL 同步来的 sysroot（--target=x86_64-linux-gnu），
---        Windows 项目用 MinGW 目标 + clangd-include/ 里的 shim；
---     3. 把结果缓存到 .cache/clangd-db/<项目名-哈希>/，用 --compile-commands-dir 指给它。
---   原始数据库的参数顺序 / -I / -D / 编译选项全部保留，所以仍然是"编译数据库优先"。
local clangd_db = require("config.clangd_db")

--- Linux sysroot（见 lua/config/clangd_sysroot.lua）：
---   有它时 Linux 项目按真实 glibc/libstdc++ 头文件解析（arpa/inet.h、sys/epoll.h、
---   linux/* 全都能找到）；没有它时退回 MinGW + clangd-include/ 里的 shim。
local clangd_sysroot = require("config.clangd_sysroot")

--- 每次启动 clangd 时现算（sysroot 可能在本次会话里才同步好，不能提前缓存）
--- @return table
local function db_options()
  local linux = clangd_sysroot.include_dirs()
  return {
    clang = clang,
    target = "x86_64-w64-windows-gnu",
    shim = shim_dir,
    compat = compat_header,
    c_includes = c_includes,
    cxx_includes = cxx_includes,
    linux_sysroot = linux and clangd_sysroot.dir() or nil,
    linux_target = linux and clangd_sysroot.triple() or nil,
    linux_c_includes = linux and linux.c or nil,
    linux_cxx_includes = linux and linux.cxx or nil,
  }
end

--- 每个项目（root_dir）对应的平台类型："linux" | "windows"。
--- clangd 的 fallbackFlags 是客户端级的，所以在 before_init 里按项目动态塞进去：
--- Linux 项目（或没有编译数据库但已同步 sysroot 的项目）用 Linux 头文件解析，
--- 否则用 MinGW + shim。
local project_modes = {}

--- @param root string?
--- @return string
local function root_key(root)
  return (root or ""):gsub("\\", "/"):gsub("/+$", ""):lower()
end

--- 生成该项目的 fallbackFlags（没有编译数据库覆盖的文件会用到）
--- @param lang "c"|"cxx"
--- @return string[]?
local function project_fallback_flags(lang)
  return clangd_sysroot.fallback_flags(lang)
end

--- 给某个语言生成 before_init 回调：按项目类型替换 clangd 的 fallbackFlags
--- @param lang "c"|"cxx"
--- @return fun(params: table, config: vim.lsp.ClientConfig)
local function make_before_init(lang)
  return function(params, config)
    local mode = project_modes[root_key(config and config.root_dir)]
    if mode ~= "linux" then
      return
    end
    local flags = project_fallback_flags(lang)
    if not flags then
      return
    end
    -- 浅拷贝替换 fallbackFlags（不要用 tbl_deep_extend：列表会按下标合并，
    -- 旧的 MinGW/shim 参数可能残留下来）
    params.initializationOptions =
      vim.tbl_extend("force", params.initializationOptions or {}, { fallbackFlags = flags })
  end
end

--- clangd 的基础命令行（注意：clangd 遇到不认识的参数会直接 exit 1，别乱加）
--- @return string[]
local function clangd_base_args()
  return {
    clangd,
    "--background-index",
    "--clang-tidy",
    "--header-insertion=never",
    "--completion-style=detailed",
    "--all-scopes-completion",
    "-j=4",
  }
end

--- 给某个项目准备 clangd 启动参数：基础参数 + 指向"翻译版编译数据库"的目录。
--- 同时记下该项目的平台类型，供 before_init 选 fallbackFlags。
--- @param root_dir string?
--- @return string[]
local function clangd_args(root_dir)
  local args = clangd_base_args()
  if root_dir and root_dir ~= "" then
    local db_dir, mode = clangd_db.prepare(root_dir, db_options())
    if db_dir then
      args[#args + 1] = "--compile-commands-dir=" .. db_dir
    end
    -- 没有编译数据库时：sysroot 已就绪就按 Linux 解析（课程项目基本都是 WSL 里的 Linux 代码）
    mode = mode or (clangd_sysroot.is_ready() and "linux" or "windows")
    if vim.g.clangd_fallback == "linux" or vim.g.clangd_fallback == "windows" then
      mode = vim.g.clangd_fallback
    end
    project_modes[root_key(root_dir)] = mode
  end
  return args
end

--- vim.lsp 的 cmd 函数：LazyVim 是每个项目（root_dir）一个 clangd 客户端，
--- 在这里根据项目的 root_dir 决定用哪一份编译数据库。
--- @param dispatchers vim.lsp.rpc.Dispatchers
--- @param config vim.lsp.ClientConfig
local function clangd_spawn(dispatchers, config)
  local ok, args = pcall(clangd_args, config and config.root_dir)
  if not ok then
    vim.notify("clangd: 生成编译数据库失败：" .. tostring(args), vim.log.levels.WARN)
    args = clangd_base_args()
  end
  return vim.lsp.rpc.start(args, dispatchers)
end

--- 停掉 clangd 客户端（返回是否真的停过）
--- @return boolean
local function stop_clangd_clients()
  local stopped = false
  for _, client in ipairs(vim.lsp.get_clients()) do
    if client.name == "clangd" or client.name == "clangd_c" then
      -- 用优雅关闭（shutdown + exit），而不是 stop(true) 直接 SIGTERM，
      -- 否则 Neovim 会提示 "Client ... quit with exit code 1 and signal 15"，看着像出错。
      client:stop()
      stopped = true
    end
  end
  return stopped
end

--- 重新触发 vim.lsp.enable 的 FileType 回调，让它按 buffer 重新拉起 clangd。
--- 注意不能写成 nvim_exec_autocmds("FileType", { pattern = ft, buffer = bufnr })：
--- Neovim 不允许 pattern 和 buffer 同时出现（会报 "Conflict: 'pattern' not allowed with 'buf'"）。
--- 这里直接用 vim.lsp.enable 的公开行为：重新 enable 时它会 doautoall
--- "nvim.lsp.enable FileType"，带正确的 buffer 上下文，而且只跑 LSP 自己的这组回调，
--- 不会把 indent / treesitter 等无关的 FileType 处理器再跑一遍。
local function reload_clangd_buffers()
  local ok, err = pcall(vim.lsp.enable, { "clangd_c", "clangd" })
  if ok then
    return
  end
  -- 兜底（一般不会走到）：逐个 buffer 触发，buffer 用 nvim_buf_call 临时切过去
  vim.notify("clangd: 重新启用失败，改用逐 buffer 触发：" .. tostring(err), vim.log.levels.WARN)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then
      local ft = vim.bo[bufnr].filetype
      if ft == "c" or ft == "cpp" then
        pcall(vim.api.nvim_buf_call, bufnr, function()
          vim.api.nvim_exec_autocmds("FileType", { pattern = ft, modeline = false })
        end)
      end
    end
  end
end

--- 清掉编译数据库缓存并重启 clangd（sysroot 同步后 target 可能从 MinGW 换成 Linux）
local function restart_clangd()
  local stopped = stop_clangd_clients()
  vim.defer_fn(function()
    clangd_db.clear_all()
    if stopped then
      reload_clangd_buffers()
    end
  end, 500)
end

--- 从 WSL 同步 sysroot，并在替换旧目录前先停掉 clangd（避免文件被占用）
--- @param distro string?
--- @param cb fun(ok: boolean, msg: string)?
local function sync_sysroot(distro, cb)
  local stopped = false
  clangd_sysroot.sync({
    distro = distro,
    on_before_swap = function()
      stopped = stop_clangd_clients() or stopped
    end,
  }, function(ok, msg)
    if stopped then
      vim.defer_fn(function()
        clangd_db.clear_all()
        reload_clangd_buffers()
      end, 500)
    end
    if cb then
      cb(ok, msg)
    end
  end)
end

--- 打开 C/C++ 文件时在后台检查一次：sysroot 没同步就同步；指纹变了（发行版升级、
--- 头文件包升级）就自动重新同步。整个 nvim 会话只检查一次。
local sysroot_checked = false
local function auto_update_sysroot()
  if sysroot_checked then
    return
  end
  sysroot_checked = true
  if clangd == "clangd" or vim.g.clangd_sysroot_auto == false or not clangd_sysroot.has_wsl() then
    return
  end

  if not clangd_sysroot.is_ready() then
    vim.notify(
      "clangd: 正在从 WSL 同步 Linux 头文件（只需一次，之后自动检查更新）…",
      vim.log.levels.INFO
    )
    sync_sysroot(nil, function(ok, msg)
      vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.WARN)
    end)
    return
  end

  local meta = clangd_sysroot.read_meta()
  clangd_sysroot.query_fingerprint(meta and meta.distro or nil, function(fingerprint, distro)
    if not fingerprint then
      return -- WSL 不可用：继续用现有 sysroot
    end
    if meta and meta.fingerprint == fingerprint then
      return
    end
    vim.notify("clangd: 检测到 WSL 头文件有更新，正在重新同步 sysroot…", vim.log.levels.INFO)
    sync_sysroot(distro, function(ok, msg)
      vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.WARN)
    end)
  end)
end

--- 排查用：:ClangdFlags 打印实际算出来的路径、兜底参数和编译数据库状态
vim.api.nvim_create_user_command("ClangdFlags", function()
  vim.notify(
    table.concat({
      "clangd  : " .. clangd,
      "clangfmt: " .. clang_format,
      "gcc     : " .. tostring(gcc),
      "shim    : " .. tostring(shim_dir),
      "compat  : " .. tostring(compat_header),
      "linux   : "
        .. (
          clangd_sysroot.is_ready() and (clangd_sysroot.dir() .. "（target " .. clangd_sysroot.triple() .. "）")
          or "未同步（用 MinGW + shim）"
        ),
      "C   : " .. table.concat(c_flags, " "),
      "C++ : " .. table.concat(cpp_flags, " "),
    }, "\n"),
    vim.log.levels.INFO
  )
end, { desc = "Show clangd fallback flags / resolved paths" })

--- 排查用：:ClangdDb 看当前项目有没有编译数据库、用的是哪种模式
vim.api.nvim_create_user_command("ClangdDb", function()
  local root = root_for(0)
  vim.notify(clangd_db.describe(root, db_options()) .. "\n" .. clangd_sysroot.status(), vim.log.levels.INFO)
end, { desc = "Show clangd compile database bridge status" })

--- 重新 configure 之后刷新：清掉编译数据库缓存并重启 clangd
vim.api.nvim_create_user_command("ClangdRefresh", function()
  restart_clangd()
end, { desc = "Regenerate clangd compile DB and restart clangd" })

--- 手动从 WSL 同步 Linux 头文件；可选参数指定发行版
vim.api.nvim_create_user_command("ClangdSysrootSync", function(args)
  local distro = args.args ~= "" and vim.trim(args.args) or nil
  vim.notify("clangd: 正在从 WSL 同步 Linux 头文件…", vim.log.levels.INFO)
  sync_sysroot(distro, function(ok, msg)
    vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.ERROR)
  end)
end, { nargs = "?", desc = "Sync Linux headers from WSL into clangd sysroot" })

-- 插件加载（第一次打开 C/C++ 文件）后，在后台检查/同步 sysroot
vim.schedule(auto_update_sysroot)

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
        -- cmd 是函数：启动前会按项目的 root_dir 准备翻译版编译数据库
        -- （/mnt/d → D:/、合并兜底参数），见上面的 clangd_spawn / clangd_db
        cmd = clangd_spawn,
        filetypes = { "c" },
        root_dir = find_root,
        -- 按项目平台替换 fallbackFlags（Linux 项目用 sysroot 的真实头文件）
        before_init = make_before_init("c"),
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
          -- 函数 cmd：按项目 root_dir 决定用哪份编译数据库（见 clangd_spawn）
          cmd = clangd_spawn,
          -- C++ 的文件类型；C 交给上面的 clangd_c
          filetypes = { "cpp", "cuda", "objc", "objcpp" },
          root_dir = find_root,
          -- 按项目平台替换 fallbackFlags（C++ 需要 sysroot 里有 libstdc++ 才走 Linux）
          before_init = make_before_init("cxx"),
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
              -- 默认风格：LLVM + 4 空格缩进 + 120 列 + 命名空间内容也缩进
              -- （LLVM 默认 NamespaceIndentation: None，会把 namespace 里的内容顶格）
              return {
                "--style={BasedOnStyle: LLVM, IndentWidth: 4, TabWidth: 4, UseTab: Never, ColumnLimit: 120, AlignEscapedNewlines: DontAlign, NamespaceIndentation: All}",
              }
            end
          end,
        },
      },
    },
  },
}
