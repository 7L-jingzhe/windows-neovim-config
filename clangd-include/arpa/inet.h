/* clangd 专用的 POSIX 兼容头文件（LSP only）
 *
 * Windows/MinGW 上没有 arpa/inet.h，clangd 会报
 *   'arpa/inet.h' file not found
 * 这里用 Winsock2 顶上，让 clangd 的语法分析能继续。
 *
 * 注意：
 *   - 这个目录只在 lang-cpp.lua 里通过 -idirafter 传给 clangd，
 *     真实编译（gcc / cmake）完全不会用到；
 *   - 它只负责“让头文件找得到”，POSIX 语义（比如 bzero / pthread 细节）不等价；
 *     真正要编译/运行请仍然在 Linux、WSL 或 MSYS2 环境里做。
 */
#ifndef CLANGD_SHIM_ARPA_INET_H
#define CLANGD_SHIM_ARPA_INET_H

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <winsock2.h>
#include <ws2tcpip.h>

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* glibc 有 inet_aton，Winsock 只有 inet_pton，这里补一个等价的内联实现 */
static __inline int inet_aton(const char *cp, struct in_addr *inp) {
  return inet_pton(AF_INET, cp, inp) == 1;
}

#ifdef __cplusplus
}
#endif

#endif /* CLANGD_SHIM_ARPA_INET_H */
