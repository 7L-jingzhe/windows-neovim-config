-- 编译数据库（compile_commands.json）的“Windows 适配 + 兜底合并”层
--
-- 背景（为什么需要这个文件）：
--   课程项目经常是在 WSL 里跑 cmake，生成的 compile_commands.json 里全是
--     /mnt/d/data/... 这种 Linux 路径，编译器也是 /usr/bin/cc。
--   clangd 一旦读到这个数据库，就会把它当成“权威配置”（编译数据库优先于 LSP 的
--   fallbackFlags），于是出现两个问题：
--     1. -I/mnt/d/... 在 Windows 上根本不存在 → 项目自己的头文件反而找不到；
--     2. /usr/bin/cc 在 Windows 上也不存在。
--
-- 本模块做的事（结果仍然是“编译数据库优先”）：
--   1. 找到项目里的 compile_commands.json；
--   2. 把 /mnt/<盘符>/xxx 翻译成 <盘符>:/xxx，把不存在的编译器换成 Windows 上的 clang；
--   3. 在每条编译命令末尾追加 lang-cpp.lua 里的兜底参数（MinGW 头文件、POSIX 头文件
--      shim），这样编译数据库没覆盖到的头文件也找得到；
--   4. 把结果写进 nvim 配置目录下的缓存（.cache/clangd-db/，不动项目目录），
--      再让 clangd 用 --compile-commands-dir 指向这份“翻译版”数据库。
--
-- 原始数据库的参数顺序、-I / -D / 编译选项全部保留，只是路径被翻译、末尾追加兜底，
-- 所以“编译数据库优先”这一点没有改变，只是把它变成 Windows 上也能用的版本。

local uv = vim.uv or vim.loop

local M = {}

--- 生成逻辑变了就把这个数字 +1，旧缓存会自动失效
local SCHEMA = 3

--- 这些参数的取值是路径，需要做 /mnt/d → D:/ 的转换（长的写前面，避免前缀误匹配）
local PATH_FLAGS = {
  "--sysroot=",
  "-isysroot",
  "-cxx-isystem",
  "-isystem",
  "-idirafter",
  "-imacros",
  "-include",
  "-iquote",
  "-MF",
  "-MT",
  "-MQ",
  "-I",
  "-L",
  "-F",
  "-o",
}

--- 统一成正斜杠，方便做路径匹配 / 写进 JSON
--- @param path string
--- @return string
local function to_slash(path)
  return (path:gsub("\\", "/"))
end

--- 盘符是否存在（用来判断 /d/... 这种 MSYS 风格路径要不要转换）
--- @param drive string 单个字母
--- @return boolean
local function drive_exists(drive)
  return uv.fs_stat(drive:upper() .. ":/") ~= nil
end

--- 把 WSL / MSYS 风格的路径翻译成 Windows 路径，其他路径原样返回：
---   /mnt/d/data/a.c → D:/data/a.c
---   /d/data/a.c     → D:/data/a.c（只有 D: 存在时才转）
---   D:\data\a.c     → D:/data/a.c
--- @param path string?
--- @return string?
function M.to_windows_path(path)
  if type(path) ~= "string" or path == "" then
    return path
  end
  local p = to_slash(path)
  -- 已经是 D:/... 这种 Windows 路径
  if p:match("^%a:/") then
    return p
  end
  -- WSL 的挂载点：/mnt/d/... → D:/...
  local mnt_drive, mnt_rest = p:match("^/mnt/(%a)/(.*)$")
  if mnt_drive then
    return mnt_drive:upper() .. ":/" .. mnt_rest
  end
  -- MSYS / Git-Bash 风格：/d/... → D:/...（对应盘符真的存在才转）
  local drive, rest = p:match("^/(%a)/(.*)$")
  if drive and drive_exists(drive) then
    return drive:upper() .. ":/" .. rest
  end
  -- /usr/include 之类的系统路径没法翻译，原样保留
  return p
end

--- 把 "command" 字符串拆成参数表（POSIX 风格：空格分隔、支持单双引号和反斜杠转义）
--- @param command string
--- @return string[]
local function split_command(command)
  local args, buf = {}, {}
  local quote
  local i = 1
  local function flush()
    if #buf > 0 then
      args[#args + 1] = table.concat(buf)
      buf = {}
    end
  end
  while i <= #command do
    local c = command:sub(i, i)
    if quote then
      if c == quote then
        quote = nil
      elseif c == "\\" and quote == '"' and i < #command then
        i = i + 1
        buf[#buf + 1] = command:sub(i, i)
      else
        buf[#buf + 1] = c
      end
    elseif c == "'" or c == '"' then
      quote = c
    elseif c == "\\" and i < #command then
      i = i + 1
      buf[#buf + 1] = command:sub(i, i)
    elseif c:match("%s") then
      flush()
    else
      buf[#buf + 1] = c
    end
    i = i + 1
  end
  flush()
  return args
end

--- 参数是不是一个“绝对路径”（POSIX 绝对路径或 Windows 盘符路径）
--- @param value string
--- @return boolean
local function looks_like_path(value)
  return value:sub(1, 1) == "/" or value:match("^%a:[/\\]") ~= nil
end

--- 翻译单个参数：路径参数（-I/mnt/d/...、-isystem /mnt/d/...）里的路径要翻译，
--- 其他参数（-D、-W、-std=...）原样保留。
--- @param arg string
--- @return string
local function translate_arg(arg)
  if arg:sub(1, 1) ~= "-" then
    if looks_like_path(arg) then
      return M.to_windows_path(arg)
    end
    return arg
  end
  for _, flag in ipairs(PATH_FLAGS) do
    if arg:sub(1, #flag) == flag then
      local rest = arg:sub(#flag + 1)
      if looks_like_path(rest) then
        return flag .. M.to_windows_path(rest)
      end
      return arg
    end
  end
  return arg
end

--- 是不是“POSIX 绝对路径”（/mnt/d/... 这种；排除 //server 的 UNC 路径）
--- @param path string?
--- @return boolean
local function posix_absolute(path)
  return type(path) == "string" and path:sub(1, 1) == "/" and path:sub(1, 2) ~= "//"
end

--- 判断这条编译命令是 C 还是 C++（-x 优先，其次看扩展名；.h 按 C 处理，
--- 与 options.lua 里的 vim.g.c_syntax_for_h 保持一致）
--- @param file string
--- @param args string[]
--- @return "c"|"cxx"
local function detect_language(file, args)
  for i, arg in ipairs(args) do
    if arg == "-x" and args[i + 1] then
      return args[i + 1]:match("c%+%+") and "cxx" or "c"
    end
    local inline = arg:match("^%-x(.+)$")
    if inline then
      return inline:match("c%+%+") and "cxx" or "c"
    end
  end
  local ext = to_slash(file):match("%.([%w%+]+)$")
  ext = ext and ext:lower() or ""
  if ext == "c" or ext == "h" then
    return "c"
  end
  return "cxx"
end

--- 是不是 MSVC（cl.exe / clang-cl）——MSVC 项目不能塞 MinGW 头文件和 --target
--- @param compiler string|nil
--- @param args string[]
--- @return boolean
local function is_msvc(compiler, args)
  local name = to_slash(compiler or ""):match("([^/]+)$") or ""
  name = name:lower()
  if name == "cl.exe" or name == "clang-cl.exe" or name == "clang-cl" then
    return true
  end
  for _, arg in ipairs(args) do
    if arg == "--driver-mode=cl" or arg == "-fms-compatibility" then
      return true
    end
  end
  return false
end

--- 命令行里已经指定了目标平台就不再追加 --target（避免覆盖用户的设置）
--- @param args string[]
--- @return boolean
local function has_target(args)
  for _, arg in ipairs(args) do
    if arg == "-target" or arg:sub(1, 9) == "--target=" then
      return true
    end
  end
  return false
end

--- 把一条编译数据库记录转换成 Windows 可用的记录
--- @param entry table
--- @param opts table
--- @param root string
--- @return table?
local function build_entry(entry, opts, root)
  local file = M.to_windows_path(entry.file or "")
  if not file or file == "" then
    return nil
  end
  local directory = M.to_windows_path(entry.directory or root)

  -- 优先用 arguments；只有 command 时就拆成参数表（JSON 里两种格式都合法）
  local args
  if type(entry.arguments) == "table" and #entry.arguments > 0 then
    args = vim.deepcopy(entry.arguments)
  elseif type(entry.command) == "string" and entry.command ~= "" then
    args = split_command(entry.command)
  end
  if not args or #args == 0 then
    return nil
  end

  -- 数据库是在 Linux/WSL 里生成的吗？（目录/编译器是 POSIX 绝对路径）
  local linux_style = posix_absolute(entry.directory) or posix_absolute(args[1])

  for i = 1, #args do
    args[i] = translate_arg(args[i])
  end

  -- 编译器在 Windows 上不存在（比如 /usr/bin/cc）时换成真实的 clang。
  -- clangd 不执行它，只会用来推断默认参数，路径存在更稳。
  if opts.clang and vim.fn.executable(args[1]) == 0 then
    args[1] = opts.clang
  end

  local lang = detect_language(file, args)
  -- C++ 需要 sysroot 里有 libstdc++ 才用 Linux 模式，否则退回 MinGW（见 clangd_sysroot.lua）
  local linux_mode = linux_style
    and opts.linux_target ~= nil
    and opts.linux_c_includes ~= nil
    and (lang ~= "cxx" or opts.linux_cxx_includes ~= nil)
  if linux_mode then
    -- Linux 项目：按 Linux 目标解析，用 WSL 同步来的 sysroot 头文件。
    -- 注意这里不能再混 MinGW 头文件/shims（size_t、bits/* 会打架）。
    if not has_target(args) then
      args[#args + 1] = "--target=" .. opts.linux_target
    end
    local includes = (lang == "cxx" and opts.linux_cxx_includes) or opts.linux_c_includes
    for _, dir in ipairs(includes) do
      args[#args + 1] = "-isystem"
      args[#args + 1] = dir
    end
  else
    -- Windows 项目（或 sysroot 还没同步好）：沿用 MinGW 目标 + 兜底头文件
    if not is_msvc(args[1], args) then
      if opts.target and not has_target(args) then
        args[#args + 1] = "--target=" .. opts.target
      end
      -- 顺序和 fallbackFlags 一致：C++ 的 libstdc++ 目录要排在 C 头文件目录前面，
      -- 否则 libstdc++ 里 `#include_next <stdlib.h>` 会找不到（见 lang-cpp.lua 的注释）
      if lang == "cxx" then
        for _, dir in ipairs(opts.cxx_includes or {}) do
          args[#args + 1] = "-isystem"
          args[#args + 1] = dir
        end
      end
      for _, dir in ipairs(opts.c_includes or {}) do
        args[#args + 1] = "-isystem"
        args[#args + 1] = dir
      end
    end

    -- POSIX 头文件 shim 放最后（-idirafter 只在系统目录都找不到时才用，不会抢真实头文件）
    if opts.shim then
      args[#args + 1] = "-idirafter"
      args[#args + 1] = opts.shim
    end

    -- 少量 Linux 独有函数的声明（bzero / bcopy 这类），只影响 clangd 的语法分析
    if opts.compat then
      args[#args + 1] = "-include"
      args[#args + 1] = opts.compat
    end
  end

  return { directory = directory, file = file, arguments = args }
end

--- 在项目根目录附近找 compile_commands.json
--- 规则和 clangd 自己的查找一致：先看本目录，再看本目录的 build/，然后逐层往父目录找。
--- 这样即使 root 被识别成 lib/ 这种自带 CMakeLists.txt 的子目录，也能用项目根的数据库。
--- @param root string
--- @return string?
function M.find_compile_commands(root)
  root = M.to_windows_path(root)
  if not root or root == "" then
    return nil
  end
  local dir = root:gsub("/+$", "")
  for _ = 1, 20 do
    local candidates = {
      dir .. "/compile_commands.json",
      dir .. "/build/compile_commands.json",
    }
    for _, path in ipairs(vim.fn.glob(dir .. "/*/compile_commands.json", false, true)) do
      candidates[#candidates + 1] = M.to_windows_path(path)
    end
    for _, path in ipairs(candidates) do
      if uv.fs_stat(path) then
        return path
      end
    end
    local parent = vim.fn.fnamemodify(dir, ":h")
    if not parent or parent == "" or parent == dir then
      break
    end
    dir = M.to_windows_path(parent)
  end
  return nil
end

--- 缓存根目录：放在 nvim 配置目录里，不往项目目录写任何东西
--- @return string
function M.cache_root()
  return vim.fn.stdpath("config") .. "/.cache/clangd-db"
end

--- 每个项目一个缓存目录（名字用“项目名-路径哈希”，方便排查）
--- @param root string
--- @return string
function M.cache_dir(root)
  root = to_slash(M.to_windows_path(root) or ""):gsub("/+$", "")
  local hash = vim.fn.sha256(root:lower()):sub(1, 12)
  local name = root:match("([^/]+)$") or "project"
  name = name:gsub("[^%w%-_%.]", "_")
  return M.cache_root() .. "/" .. name .. "-" .. hash
end

--- 兜底参数的签名：gcc 目录、shim 目录变了（升级/c 盘换位置）就重新生成
--- @param opts table
--- @return string
local function flags_signature(opts)
  local parts = {
    "schema=" .. SCHEMA,
    "target=" .. tostring(opts.target),
    "shim=" .. tostring(opts.shim),
    "compat=" .. tostring(opts.compat),
    "linux_target=" .. tostring(opts.linux_target),
    "linux_sysroot=" .. tostring(opts.linux_sysroot),
  }

  for _, dir in ipairs(opts.c_includes or {}) do
    parts[#parts + 1] = "c:" .. dir
  end
  for _, dir in ipairs(opts.cxx_includes or {}) do
    parts[#parts + 1] = "cxx:" .. dir
  end
  -- Linux 模式下真正的头文件目录（sysroot 里 C++ 版本升级后也会变）
  for _, dir in ipairs(opts.linux_c_includes or {}) do
    parts[#parts + 1] = "lc:" .. dir
  end
  for _, dir in ipairs(opts.linux_cxx_includes or {}) do
    parts[#parts + 1] = "lcxx:" .. dir
  end
  return vim.fn.sha256(table.concat(parts, "\n"))
end

--- 读文件（返回 nil 表示读不到）
--- @param path string
--- @return string?
local function read_file(path)
  local fd = uv.fs_open(path, "r", 438)
  if not fd then
    return nil
  end
  local stat = uv.fs_fstat(fd)
  local data = stat and uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  return data
end

--- 写文件（自动建父目录）
--- @param path string
--- @param data string
--- @return boolean
local function write_file(path, data)
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  local fd = uv.fs_open(path, "w", 420)
  if not fd then
    return false
  end
  local ok = uv.fs_write(fd, data, 0)
  uv.fs_close(fd)
  return ok ~= nil
end

--- 为项目准备一份 Windows 可用的编译数据库，返回所在目录（给 --compile-commands-dir 用）
--- 找不到 compile_commands.json 或解析失败时返回 nil（让 clangd 走 fallbackFlags）。
--- @param root string? 项目根目录
--- @param opts table  { clang, target, shim, c_includes, cxx_includes }
--- @return string? dir
--- @return string? mode  "linux" | "windows"（数据库是 WSL 生成还是 Windows 原生）
function M.prepare(root, opts)
  opts = opts or {}
  if not root or root == "" then
    return nil
  end
  root = M.to_windows_path(root)
  local source = M.find_compile_commands(root)
  if not source then
    return nil
  end
  local stat = uv.fs_stat(source)
  if not stat then
    return nil
  end

  local dir = M.cache_dir(root)
  local target = dir .. "/compile_commands.json"
  local signature = flags_signature(opts)
  local mtime = string.format("%d.%d", stat.mtime.sec, stat.mtime.nsec)

  -- 缓存命中：源数据库没变（大小 + 修改时间）且兜底参数没变，就直接复用
  local cached = read_file(dir .. "/meta.json")
  if cached then
    local ok, meta = pcall(vim.json.decode, cached)
    if
      ok
      and type(meta) == "table"
      and meta.schema == SCHEMA
      and meta.source == source
      and meta.size == stat.size
      and meta.mtime == mtime
      and meta.flags == signature
      and uv.fs_stat(target)
    then
      return dir, meta.mode
    end
  end

  local raw = read_file(source)
  if not raw then
    return nil
  end
  local ok, database = pcall(vim.json.decode, raw)
  if not ok or type(database) ~= "table" then
    vim.notify(
      "clangd: 解析 compile_commands.json 失败：" .. source .. "\n" .. tostring(database),
      vim.log.levels.WARN
    )
    return nil
  end

  -- 数据库是 WSL/Linux 里生成的，还是 Windows 原生生成的？
  -- （决定没有数据库覆盖的文件该用 Linux 还是 MinGW 的 fallbackFlags）
  local linux_project = false
  for _, entry in ipairs(database) do
    if type(entry) == "table" then
      local compiler
      if type(entry.arguments) == "table" and #entry.arguments > 0 then
        compiler = entry.arguments[1]
      elseif type(entry.command) == "string" then
        compiler = entry.command:match("^(%S+)")
      end
      if posix_absolute(entry.directory) or posix_absolute(compiler) then
        linux_project = true
        break
      end
    end
  end

  local entries = {}
  for _, entry in ipairs(database) do
    if type(entry) == "table" then
      local built = build_entry(entry, opts, root)
      if built then
        entries[#entries + 1] = built
      end
    end
  end
  if #entries == 0 then
    return nil
  end

  local mode = linux_project and "linux" or "windows"
  local meta = {
    schema = SCHEMA,
    mode = mode,
    source = source,
    size = stat.size,
    mtime = mtime,
    flags = signature,
    generated_at = os.date("%Y-%m-%d %H:%M:%S"),
  }
  if not write_file(target, vim.json.encode(entries)) then
    return nil
  end
  write_file(dir .. "/meta.json", vim.json.encode(meta))
  return dir, mode
end

--- 清掉某个项目的缓存（改了 CMakeLists / 重新 configure 后手动刷新用）
--- @param root string?
function M.clear(root)
  if not root or root == "" then
    return
  end
  vim.fn.delete(M.cache_dir(root), "rf")
end

--- 清掉所有项目的缓存（同步 Linux sysroot 之后，target 可能从 MinGW 换成 Linux）
function M.clear_all()
  vim.fn.delete(M.cache_root(), "rf")
end

--- 排查用：:ClangdDb 输出的文字
--- @param root string?
--- @param opts table
--- @return string
function M.describe(root, opts)
  opts = opts or {}
  local lines = { "项目根    : " .. tostring(root) }
  if not root or root == "" then
    lines[#lines + 1] = "当前 buffer 不在任何项目里"
    return table.concat(lines, "\n")
  end
  if opts.linux_target then
    lines[#lines + 1] = "目标平台  : " .. opts.linux_target .. "（Linux sysroot）"
  else
    lines[#lines + 1] = "目标平台  : x86_64-w64-windows-gnu（MinGW + shim）"
  end
  local source = M.find_compile_commands(root)
  if source then
    lines[#lines + 1] = "源数据库  : " .. source
    local dir = M.cache_dir(root)
    lines[#lines + 1] = "缓存目录  : " .. dir
    lines[#lines + 1] = "缓存状态  : "
      .. (
        uv.fs_stat(dir .. "/compile_commands.json") and "已生成" or "尚未生成（下次启动 clangd 时生成）"
      )
  else
    lines[#lines + 1] = "源数据库  : 没找到（clangd 只用 fallbackFlags）"
  end
  if opts.shim and not opts.linux_target then
    local exists = vim.fn.isdirectory(opts.shim) == 1
    lines[#lines + 1] = "POSIX shim: " .. opts.shim .. (exists and "" or "（目录不存在！）")
  end
  return table.concat(lines, "\n")
end

return M
