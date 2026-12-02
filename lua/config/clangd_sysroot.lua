-- Linux sysroot（从 WSL 同步来的 glibc / libstdc++ 头文件）管理
--
-- 为什么需要它：
--   clangd 本身是 clang 前端，完全可以在 Windows 上按 Linux 目标做语法分析。
--   只要给它一套真实的 Linux 头文件（sysroot），`arpa/inet.h`、`sys/epoll.h`、
--   `linux/*`、glibc 的 `bzero` / `pthread` 语义就全是真的，不用再一个一个手写
--   shim（clangd-include/ 只是没同步 sysroot 时的兜底）。
--
-- 做法：
--   1. 用 wsl.exe 把发行版里的 /usr/include 打包成 tar.gz（写到 nvim 配置目录下）；
--   2. 用 Windows 自带的 tar.exe 解压到 .cache/linux-sysroot/usr/include；
--   3. 记下这次同步的“指纹”（发行版版本 + glibc/内核头文件/libstdc++ 包版本），
--      之后每次打开 C/C++ 文件时在后台比一次；指纹变了（比如 WSL 从 24.04 升到
--      26.04，或升级了 linux-libc-dev）就自动重新同步。
--
-- clangd 端只需要：--target=x86_64-linux-gnu + -isystem <sysroot>/usr/include/...
-- 具体合并逻辑在 lua/config/clangd_db.lua。
--
-- 可配置项（在 init.lua 或任意早于 C 文件打开的配置里设置）：
--   vim.g.clangd_wsl_distro    指定 WSL 发行版（默认自动优先选 Ubuntu*）
--   vim.g.clangd_sysroot_dir   自定义 sysroot 目录（默认 配置目录/.cache/linux-sysroot）
--   vim.g.clangd_sysroot_auto  设为 false 关闭“打开 C 文件时自动检查/同步”

local uv = vim.uv or vim.loop

local M = {}

--- Windows 上的 wsl.exe / tar.exe（优先用 System32 下的绝对路径）
local function system32(name)
  local p = "C:/Windows/System32/" .. name
  if vim.fn.executable(p) == 1 then
    return p
  end
  return name
end

local WSL = system32("wsl.exe")
local TAR = system32("tar.exe")

--- 指纹脚本：发行版版本 + glibc/内核头文件/libstdc++ 的包版本 + gcc 版本
--- 这些任意一个变了，都说明 /usr/include 里的内容可能变了
local FINGERPRINT_SCRIPT = table.concat({
  "cat /etc/os-release 2>/dev/null",
  "dpkg-query -W libc6-dev linux-libc-dev 'libstdc++-*-dev' 2>/dev/null",
  "gcc -dumpfullversion 2>/dev/null",
}, "; ")

--- sysroot 目录（可被 vim.g.clangd_sysroot_dir 覆盖）
--- @return string
function M.dir()
  return vim.g.clangd_sysroot_dir or (vim.fn.stdpath("config") .. "/.cache/linux-sysroot")
end

--- 打包用的临时 tar.gz（放在配置目录的 .cache 下，解压完就删）
--- @return string
function M.archive_path()
  return vim.fn.stdpath("config") .. "/.cache/linux-sysroot.tar.gz"
end

--- sysroot 是否已经同步好（有 glibc 的 stdio.h / features.h 就算好）
--- @return boolean
function M.is_ready()
  local root = M.dir() .. "/usr/include"
  return vim.fn.filereadable(root .. "/stdio.h") == 1 and vim.fn.filereadable(root .. "/features.h") == 1
end

--- clang 的 Linux target triple，从 sysroot 里的多架构目录名推出来
--- @return string
function M.triple()
  local root = M.dir() .. "/usr/include"
  for _, path in ipairs(vim.fn.glob(root .. "/*-linux-gnu", false, true)) do
    if vim.fn.isdirectory(path) == 1 then
      return vim.fs.basename(path)
    end
  end
  return "x86_64-linux-gnu"
end

--- 版本号比较（"13.2.0" > "12.3.0"），只用来挑最新的 libstdc++
--- @param a string
--- @param b string
--- @return boolean
local function version_gt(a, b)
  local function key(v)
    local nums = {}
    for n in v:gmatch("%d+") do
      nums[#nums + 1] = tonumber(n)
    end
    return nums
  end
  local ka, kb = key(a), key(b)
  for i = 1, math.max(#ka, #kb) do
    local x, y = ka[i] or 0, kb[i] or 0
    if x ~= y then
      return x > y
    end
  end
  return a > b
end

--- Linux 模式下要加到 clangd 命令行的 -isystem 目录（按搜索顺序排好）
---   顺序和 gcc 一致：libstdc++ → 多架构 C++ → backward → 多架构 C → /usr/include
---   cxx 为 nil 表示这个发行版里没装 libstdc++（比如只装了 gcc 没装 g++），
---   这时 C++ 文件会退回 MinGW + shim 模式（见 clangd_db.lua）。
--- @return { c: string[], cxx: string[]? }?
function M.include_dirs()
  if not M.is_ready() then
    return nil
  end
  local root = (M.dir() .. "/usr/include"):gsub("\\", "/")

  local multiarch = {}
  for _, path in ipairs(vim.fn.glob(root .. "/*-linux-gnu", false, true)) do
    path = path:gsub("\\", "/")
    if vim.fn.isdirectory(path) == 1 then
      multiarch[#multiarch + 1] = path
    end
  end

  --- C 的头文件目录
  local c = {}
  for _, path in ipairs(multiarch) do
    c[#c + 1] = path
  end
  c[#c + 1] = root

  --- C++：libstdc++ 目录要排在 C 头文件目录前面（cstdlib 里有 #include_next <stdlib.h>）
  local cxx = nil
  local versions = {}
  for _, path in ipairs(vim.fn.glob(root .. "/c++/*", false, true)) do
    path = path:gsub("\\", "/")
    if vim.fn.isdirectory(path) == 1 then
      versions[#versions + 1] = path
    end
  end
  table.sort(versions, version_gt)
  local newest = versions[1]
  if newest then
    cxx = {}
    local name = vim.fs.basename(newest)
    cxx[#cxx + 1] = newest
    for _, dir in ipairs(multiarch) do
      local path = dir .. "/c++/" .. name
      if vim.fn.isdirectory(path) == 1 then
        cxx[#cxx + 1] = path
      end
    end
    if vim.fn.isdirectory(newest .. "/backward") == 1 then
      cxx[#cxx + 1] = newest .. "/backward"
    end
    for _, path in ipairs(c) do
      cxx[#cxx + 1] = path
    end
  end

  return { c = c, cxx = cxx }
end

--- 没有编译数据库（compile_commands.json）的 Linux 项目用的 fallbackFlags。
--- clangd 的 fallbackFlags 是“客户端级”的，所以由 lang-cpp.lua 在 before_init 里
--- 按项目类型（Linux/Windows）动态塞进 initializationOptions。
--- @param lang "c"|"cxx"
--- @return string[]?
function M.fallback_flags(lang)
  local inc = M.include_dirs()
  if not inc then
    return nil
  end
  local dirs
  if lang == "cxx" then
    dirs = inc.cxx -- 没有 libstdc++（WSL 里没装 g++）时保持 nil，C++ 仍用 MinGW 兜底
  else
    dirs = inc.c
  end
  if not dirs or #dirs == 0 then
    return nil
  end
  local flags = {}
  if lang == "c" then
    flags[#flags + 1] = "-xc"
    flags[#flags + 1] = "-std=gnu11"
  end
  flags[#flags + 1] = "--target=" .. M.triple()
  for _, dir in ipairs(dirs) do
    vim.list_extend(flags, { "-isystem", dir })
  end
  return flags
end

--- 读取同步时写下的 meta.json（没有/损坏就返回 nil）
--- @return table?
function M.read_meta()
  local path = M.dir() .. "/meta.json"
  local fd = uv.fs_open(path, "r", 438)
  if not fd then
    return nil
  end
  local stat = uv.fs_fstat(fd)
  local data = stat and uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  if not data then
    return nil
  end
  local ok, meta = pcall(vim.json.decode, data)
  if ok and type(meta) == "table" then
    return meta
  end
  return nil
end

--- @param meta table
local function write_meta(meta)
  vim.fn.mkdir(M.dir(), "p")
  local path = M.dir() .. "/meta.json"
  local fd = uv.fs_open(path, "w", 420)
  if not fd then
    return
  end
  uv.fs_write(fd, vim.json.encode(meta), 0)
  uv.fs_close(fd)
end

--- 人类可读的状态（给 :ClangdDb / :ClangdFlags 用）
--- @return string
function M.status()
  local meta = M.read_meta()
  local lines = { "Linux sysroot: " .. M.dir() }
  if M.is_ready() then
    lines[#lines + 1] = "  状态  : 已就绪（target " .. M.triple() .. "）"
    if meta then
      lines[#lines + 1] = "  来源  : " .. (meta.distro ~= "" and meta.distro or "默认发行版")
      lines[#lines + 1] = "  同步于: " .. tostring(meta.synced_at)
    else
      lines[#lines + 1] = "  同步于: 未知（meta.json 缺失）"
    end
  else
    lines[#lines + 1] = "  状态  : 未同步（打开 C 文件会自动同步，或执行 :ClangdSysrootSync）"
  end
  return table.concat(lines, "\n")
end

--- 有没有可用的 wsl.exe
--- @return boolean
function M.has_wsl()
  return vim.fn.executable(WSL) == 1
end

--- Windows 路径 → WSL 里的 /mnt/<盘符> 路径
--- @param path string
--- @return string
function M.to_wsl_path(path)
  local p = (path:gsub("\\", "/"))
  local drive, rest = p:match("^(%a):/(.*)$")
  if drive then
    return "/mnt/" .. drive:lower() .. "/" .. rest
  end
  return p
end

--- 给 sh -c 用的单引号转义
--- @param s string
--- @return string
local function shell_quote(s)
  return "'" .. s:gsub("'", [['\'']]) .. "'"
end

--- WSL 的 -l -q 输出是 UTF-16LE，这里转成 UTF-8
--- @param bytes string
--- @return string
local function decode_utf16le(bytes)
  if type(bytes) ~= "string" or bytes == "" then
    return ""
  end
  local out = {}
  local i = 1
  while i + 1 <= #bytes do
    local cp = bytes:byte(i) + bytes:byte(i + 1) * 256
    i = i + 2
    if cp == 0 or cp == 0xFEFF then
      -- 跳过 NUL 和 BOM
    elseif cp < 0x80 then
      out[#out + 1] = string.char(cp)
    elseif cp < 0x800 then
      out[#out + 1] = string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    else
      out[#out + 1] = string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
    end
  end
  return table.concat(out)
end

--- 跑一个进程（回调统一包到主循环里，避免 fast event 里调用 vim.fn）
--- @param cmd string[]
--- @param opts table
--- @param cb fun(res: table)
local function run(cmd, opts, cb)
  local wrapped = vim.schedule_wrap(function(res)
    cb(res or { code = -1, stdout = "", stderr = "" })
  end)
  local ok, err = pcall(vim.system, cmd, opts, wrapped)
  if not ok then
    vim.schedule(function()
      cb({ code = -1, stdout = "", stderr = tostring(err) })
    end)
  end
end

--- 在某个 WSL 发行版里执行命令（distro 为空字符串表示默认发行版）
--- @param distro string
--- @param argv string[]
--- @param opts table
--- @param cb fun(res: table)
local function run_in_distro(distro, argv, opts, cb)
  local cmd = { WSL }
  if distro and distro ~= "" then
    vim.list_extend(cmd, { "-d", distro })
  end
  vim.list_extend(cmd, { "-e" })
  vim.list_extend(cmd, argv)
  run(cmd, opts, cb)
end

--- 列出 WSL 发行版（拿不到就返回空表）
--- @param cb fun(names: string[])
local function list_distros(cb)
  if not M.has_wsl() then
    return cb({})
  end
  run({ WSL, "-l", "-q" }, { text = false }, function(res)
    local names = {}
    local bytes = res.stdout or ""
    -- 正常是 UTF-16LE（含 NUL 字节）；个别情况是 UTF-8，按 NUL 判断一下
    local text = bytes:find("\0", 1, true) and decode_utf16le(bytes) or bytes
    for line in text:gmatch("[^\r\n]+") do
      line = vim.trim(line)
      if line ~= "" then
        names[#names + 1] = line
      end
    end
    cb(names)
  end)
end

--- 自动挑选发行版的顺序：Ubuntu* 优先，然后其他（排除 docker-desktop）
--- @param names string[]
--- @return string[]
local function candidates(names)
  local out = {}
  for _, name in ipairs(names) do
    if name:match("^Ubuntu") then
      out[#out + 1] = name
    end
  end
  for _, name in ipairs(names) do
    if not name:match("^Ubuntu") and not name:match("^docker%-desktop") then
      out[#out + 1] = name
    end
  end
  return out
end

--- 查询“当前 WSL 头文件指纹”。会依次尝试：指定发行版 → 自动列表（Ubuntu* 优先）
--- → 默认发行版，第一个能跑通的就用。WSL 不可用时回调 nil。
--- @param pref string? 优先尝试的发行版（meta 里记录的）
--- @param cb fun(fingerprint: string?, distro: string)
function M.query_fingerprint(pref, cb)
  local list = {}
  if pref and pref ~= "" then
    list[#list + 1] = pref
  end
  list_distros(function(names)
    for _, name in ipairs(candidates(names)) do
      list[#list + 1] = name
    end
    -- 默认发行版排最后：它可能是精简环境（没装 libc6-dev/g++），不如按名字挑
    list[#list + 1] = ""

    local seen, uniq = {}, {}
    for _, name in ipairs(list) do
      if not seen[name] then
        seen[name] = true
        uniq[#uniq + 1] = name
      end
    end
    local function attempt(i)
      if i > #uniq then
        return cb(nil, "")
      end
      local distro = uniq[i]
      run_in_distro(distro, { "sh", "-c", FINGERPRINT_SCRIPT }, { text = true }, function(res)
        if res.code == 0 and vim.trim(res.stdout or "") ~= "" then
          return cb(vim.fn.sha256(res.stdout), distro)
        end
        attempt(i + 1)
      end)
    end
    attempt(1)
  end)
end

--- 删目录（Windows 上 clangd 可能还短暂占着文件，重试几次）
--- @param path string
--- @return boolean
local function remove_tree(path)
  for _ = 1, 5 do
    vim.fn.delete(path, "rf")
    if uv.fs_stat(path) == nil then
      return true
    end
    vim.wait(200)
  end
  return uv.fs_stat(path) == nil
end

--- 从 WSL 同步 /usr/include 到本地 sysroot（异步，完成后回调）
--- opts.on_before_swap：解压成功、准备替换旧 sysroot 之前调用（用来先停掉 clangd，避免文件被占用）
--- @param opts { distro?: string, on_before_swap?: fun() }?
--- @param cb fun(ok: boolean, msg: string)
function M.sync(opts, cb)
  opts = opts or {}
  cb = cb or function() end

  local function finish(ok, msg)
    vim.schedule(function()
      cb(ok, msg)
    end)
  end

  if not M.has_wsl() then
    return finish(
      false,
      "找不到 wsl.exe，无法同步 Linux 头文件（clangd 会继续用 clangd-include/ 里的 shim）"
    )
  end

  M.query_fingerprint(opts.distro, function(fingerprint, distro)
    if not fingerprint then
      return finish(false, "没有可用的 WSL 发行版（或 WSL 启动失败），无法同步 Linux 头文件")
    end

    local archive = M.archive_path()
    vim.fn.mkdir(vim.fn.fnamemodify(archive, ":h"), "p")
    vim.fn.delete(archive)

    local command = "tar -chzf " .. shell_quote(M.to_wsl_path(archive)) .. " -C / usr/include"
    run_in_distro(distro, { "sh", "-c", command }, { text = true }, function(pack)
      local stat = uv.fs_stat(archive)
      -- tar 的退出码 1 通常只是“读取时文件变了”之类的警告，只要包有效就继续
      if (pack.code ~= 0 and (pack.code > 1 or not stat)) or not stat or stat.size < 1024 then
        return finish(false, "从 WSL 打包 /usr/include 失败：\n" .. (pack.stderr or ""))
      end

      -- 解压到临时目录，成功后再整体替换旧 sysroot（避免同步一半把旧数据弄坏）
      local staging = M.dir() .. ".new"
      remove_tree(staging)
      vim.fn.mkdir(staging, "p")
      run({ TAR, "-xzf", archive, "-C", staging }, { text = true }, function(extract)
        local probe = staging .. "/usr/include/stdio.h"
        if (extract.code ~= 0 and extract.code > 1) or vim.fn.filereadable(probe) == 0 then
          remove_tree(staging)
          vim.fn.delete(archive)
          return finish(false, "解压 sysroot 失败：\n" .. (extract.stderr or ""))
        end

        if opts.on_before_swap then
          pcall(opts.on_before_swap)
        end

        if not remove_tree(M.dir()) then
          remove_tree(staging)
          vim.fn.delete(archive)
          return finish(
            false,
            "旧 sysroot 被占用，删不掉：" .. M.dir() .. "\n请先 :ClangdRefresh 后再 :ClangdSysrootSync"
          )
        end
        local moved = vim.fn.rename(staging, M.dir()) == 0
        vim.fn.delete(archive)
        if not moved then
          remove_tree(staging)
          return finish(false, "移动 sysroot 失败：" .. staging .. " → " .. M.dir())
        end

        write_meta({
          schema = 1,
          distro = distro,
          fingerprint = fingerprint,
          synced_at = os.date("%Y-%m-%d %H:%M:%S"),
          files = "usr/include",
        })
        finish(
          true,
          ("Linux sysroot 已同步：%s（%s）"):format(M.dir(), distro ~= "" and distro or "默认发行版")
        )
      end)
    end)
  end)
end

return M
