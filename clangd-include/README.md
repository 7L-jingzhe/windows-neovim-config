# clangd-include —— clangd 专用的 POSIX 头文件 shim（兜底）

> **注意**：现在的首选方案是 [Linux sysroot](../lua/config/clangd_sysroot.lua)：从 WSL
> 同步真实的 `/usr/include`，clangd 用 `--target=x86_64-linux-gnu` 直接解析，不需要
> 这里的手写 shim。这个目录只在 **sysroot 还没同步好**、或者项目是 **Windows 原生
> 项目**（MinGW 目标）时才会被用到。

这个目录**只给 clangd（Neovim 的 LSP）做语法分析用**，不参与任何真实编译：

- 由 `lua/plugins/lang-cpp.lua` 通过 `-idirafter <这个目录>` 传给 clangd；
- 真实编译（gcc / cmake / make）完全不会读取这里，因此不会影响程序行为；
- 只是让 clangd 别报 `'arpa/inet.h' file not found` 这类“Windows 上根本没有
  Linux 头文件”的错误。

目前提供：

| 文件 | 用途 |
| --- | --- |
| `arpa/inet.h` | `inet_pton` / `inet_ntop` / `inet_ntoa` / `inet_aton` |
| `netinet/in.h` | `sockaddr_in` / `htons` / `ntohs` / `IPPROTO_*` / `in_port_t` |
| `sys/socket.h` | `socket` / `bind` / `listen` / `accept` / `recv` / `send` |
| `clangd-compat.h` | 用 `-include` 提前声明 `bzero` / `bcopy`（glibc 独有） |

`-idirafter` 的含义是“所有系统目录都找不到时才用它”，所以真实存在的 MinGW 头文件
优先级更高，不会被这些 shim 抢掉；`clangd-compat.h` 只做函数声明，不会把实现带进来。

**注意**：shim 只解决“头文件/少数 POSIX 函数找不到”，不保证语义等价。像在 C 语言里
没 `#include <stdbool.h>` 就写 `true`，clangd 仍然会报未声明——那是代码本身的问题，
不是这里的路径问题。要真正编译/运行这些 Linux 程序，请在 WSL 或 Linux 里做。
