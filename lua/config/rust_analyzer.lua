-- rust-analyzer 的查找与自动安装（被 lua/plugins/lang-rust.lua 使用）
--
-- 背景：本机 rustup 默认工具链是 stable-x86_64-pc-windows-gnu，而 rust-analyzer 组件
-- 在 GNU 宿主上没有发布，PATH 上的 rust-analyzer.exe 只是 rustup 代理，直接启动必然失败：
--   error: Unknown binary 'rust-analyzer.exe' in official toolchain 'stable-x86_64-pc-windows-gnu'
-- 所以这里按优先级找一份真正能用的 rust-analyzer：
--   1. 之前自动下载好的（stdpath("data")/rust-analyzer/rust-analyzer.exe）
--   2. mason 安装的（官方预编译版，:Mason 里名字是 rust-analyzer）
--   3. 任意 rustup 工具链里的（例如 rustup component add rust-analyzer --toolchain ...-msvc）
--   4. PATH 上不是 rustup 代理的那份（例如 scoop install rust-analyzer）
--   5. 都没有 → 用 PowerShell 从 GitHub（先走 gh-proxy 镜像）下载官方 msvc 版并解压，
--      成功后自动 :RustAnalyzer start
--
-- 开关（放在 config/options.lua 或任何启动时执行的地方）：
--   vim.g.rust_analyzer_auto_install = false  -- 不自动下载，只提示手动安装命令
--   vim.g.rust_analyzer_warn = false          -- 完全不要这条提示

local M = {}

local URLS = {
  "https://gh-proxy.com/https://github.com/rust-lang/rust-analyzer/releases/latest/download/rust-analyzer-x86_64-pc-windows-msvc.zip",
  "https://github.com/rust-lang/rust-analyzer/releases/latest/download/rust-analyzer-x86_64-pc-windows-msvc.zip",
}

local MANUAL = "scoop install rust-analyzer / rustup component add rust-analyzer --toolchain stable-x86_64-pc-windows-msvc"

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "rust-analyzer" })
end

local function install_dir()
  return vim.fn.stdpath("data") .. "/rust-analyzer"
end

local function zip_path()
  return install_dir() .. "/rust-analyzer.zip"
end

local function exe_path()
  return install_dir() .. "/rust-analyzer.exe"
end

local function log_file()
  local ok, dir = pcall(vim.fn.stdpath, "log")
  if not ok or type(dir) ~= "string" or dir == "" then
    return vim.fn.tempname() .. "-rust-analyzer.log"
  end
  return dir .. "/rust-analyzer.log"
end

local function powershell()
  for _, exe in ipairs({ "pwsh", "powershell" }) do
    local path = vim.fn.exepath(exe)
    if path ~= "" then
      return path
    end
  end
  return "powershell"
end

--- 之前自动下载好的那份
local function from_download()
  if vim.fn.executable(exe_path()) == 1 then
    return exe_path()
  end
end

--- mason 安装的那份
local function from_mason()
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return
  end
  local found, pkg = pcall(registry.get_package, "rust-analyzer")
  if not (found and pkg:is_installed()) then
    return
  end
  local base = pkg:get_install_path()
  for _, exe in ipairs({ base .. "/rust-analyzer.exe", base .. "/rust-analyzer" }) do
    if vim.fn.executable(exe) == 1 then
      return exe
    end
  end
end

--- 任意 rustup 工具链里的那份
local function from_rustup()
  local roots = {}
  -- 从 PATH 上的 rustc（rustup 代理）反推 rustup 根目录：<root>/.cargo/bin/rustc.exe
  local rustc = vim.fn.exepath("rustc")
  if rustc ~= "" then
    local root = vim.fn.fnamemodify(vim.fn.fnamemodify(vim.fn.fnamemodify(rustc, ":h"), ":h"), ":h")
    if root ~= "" then
      roots[#roots + 1] = root .. "/.rustup"
    end
  end
  if vim.env.RUSTUP_HOME and vim.env.RUSTUP_HOME ~= "" then
    roots[#roots + 1] = vim.env.RUSTUP_HOME
  end
  local home = (vim.uv or vim.loop).os_homedir()
  if home then
    roots[#roots + 1] = home .. "/.rustup"
  end
  for _, root in ipairs(roots) do
    local pattern = root:gsub("\\", "/") .. "/toolchains/*/bin/rust-analyzer.exe"
    for _, exe in ipairs(vim.split(vim.fn.glob(pattern), "\n")) do
      if exe ~= "" and vim.fn.executable(exe) == 1 then
        return exe
      end
    end
  end
end

--- PATH 上不是 rustup 代理的那份
local function from_path()
  local path = vim.fn.exepath("rust-analyzer")
  if path ~= "" and not path:lower():find("rustup", 1, true) then
    return path
  end
end

--- 找到的路径缓存起来：每开一个 .rs 都会调用 cmd()，
--- 而 from_mason() 会去 require("mason-registry")（触发 mason 加载、解析 registry.json），
--- 缓存后打开 Rust 文件就不会反复做这些事。
local cached

--- 找一份可用的 rust-analyzer，找不到返回 nil
function M.find()
  if cached and vim.fn.executable(cached) == 1 then
    return cached
  end
  cached = from_download() or from_mason() or from_rustup() or from_path()
  return cached
end

--- 每个会话最多提示一次，且尽量短
local function warn_once()
  if vim.g.rust_analyzer_warn == false or vim.g._rust_analyzer_warned then
    return
  end
  vim.g._rust_analyzer_warned = true

  if vim.g.rust_analyzer_auto_install == false then
    notify(
      ("没找到可用的 rust-analyzer（PATH 上那个只是 rustup 代理）。请手动安装：%s"):format(MANUAL),
      vim.log.levels.WARN
    )
    return
  end

  notify("没找到可用的 rust-analyzer，正在后台下载官方预编译版（约 15MB）…下载完成前请不要退出 nvim。")
end

--- 用 PowerShell 下载 + 解压（不依赖 curl / tar / 7z）
--- @param cb? fun()
function M.install(cb)
  cb = cb or function()
    pcall(vim.cmd, "RustAnalyzer start")
  end

  if M.find() then
    return cb()
  end
  if vim.g.rust_analyzer_auto_install == false then
    warn_once()
    return
  end
  if M.installing then
    return -- 已经在下，等它自己的回调
  end
  M.installing = true

  if not vim.system then
    M.installing = false
    notify("当前 Neovim 没有 vim.system，无法自动下载。请手动安装：" .. MANUAL, vim.log.levels.ERROR)
    return
  end

  local dir = install_dir()
  vim.fn.mkdir(dir, "p")
  local zip = zip_path()

  local function run(ps, on_done)
    vim.system({ powershell(), "-NoProfile", "-NonInteractive", "-Command", ps }, { text = true }, function(res)
      vim.schedule(function()
        on_done(res)
      end)
    end)
  end

  local function extract()
    local ps = ("Expand-Archive -LiteralPath '%s' -DestinationPath '%s' -Force"):format(zip, dir)
    run(ps, function(res)
      M.installing = false
      if res.code == 0 and vim.fn.executable(exe_path()) == 1 then
        cached = nil -- 让 find() 重新找一次，用上刚下载好的这份
        notify("下载完成，rust-analyzer 已就绪。")
        cb()
      else
        notify("解压失败：" .. tostring(res.stderr) .. "｜可手动安装：" .. MANUAL, vim.log.levels.ERROR)
      end
    end)
  end

  local function download(i)
    local url = URLS[i]
    local ps = "$ProgressPreference='SilentlyContinue'; "
      .. "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; "
      .. ("Invoke-WebRequest -UseBasicParsing -Uri '%s' -OutFile '%s'"):format(url, zip)
    run(ps, function(res)
      local stat = (vim.uv or vim.loop).fs_stat(zip)
      local ok = res.code == 0 and stat ~= nil and stat.size > 1024 * 1024
      if ok then
        extract()
      elseif i < #URLS then
        notify("第 1 个源失败，改用直连 GitHub 重试…", vim.log.levels.WARN)
        download(i + 1)
      else
        M.installing = false
        notify("下载失败：" .. tostring(res.stderr) .. "｜可手动安装：" .. MANUAL, vim.log.levels.ERROR)
      end
    end)
  end

  warn_once()
  download(1)
end

--- rustaceanvim 的 server.cmd：找到就用，找不到返回空命令（不挂载）并后台下载
function M.cmd()
  local exe = M.find()
  if exe then
    return { exe, "--log-file", log_file() }
  end
  M.install()
  return { "", "--log-file", log_file() }
end

return M
