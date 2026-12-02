/* clangd 专用的 POSIX 兼容头文件（LSP only）
 *
 * Windows/MinGW 上没有 sys/socket.h，这里用 Winsock2 顶上，让 socket() / bind() /
 * listen() / accept() / recv() / send() / sockaddr_in 这些声明都能被 clangd 看到。
 *
 * 只在 lang-cpp.lua 里通过 -idirafter 传给 clangd，真实编译不会用到。
 */
#ifndef CLANGD_SHIM_SYS_SOCKET_H
#define CLANGD_SHIM_SYS_SOCKET_H

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <winsock2.h>
#include <ws2tcpip.h>

#include <sys/types.h>

#endif /* CLANGD_SHIM_SYS_SOCKET_H */
