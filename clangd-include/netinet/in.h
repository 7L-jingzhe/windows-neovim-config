/* clangd 专用的 POSIX 兼容头文件（LSP only）
 *
 * Windows/MinGW 上没有 netinet/in.h，这里用 Winsock2 顶上，并补几个 glibc 里
 * 才有的类型名（in_port_t / in_addr_t），避免 clangd 报错。
 *
 * 只在 lang-cpp.lua 里通过 -idirafter 传给 clangd，真实编译不会用到。
 */
#ifndef CLANGD_SHIM_NETINET_IN_H
#define CLANGD_SHIM_NETINET_IN_H

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <winsock2.h>
#include <ws2tcpip.h>

#include <stdint.h>

/* glibc 的类型名，Winsock 没有 */
#ifndef _IN_PORT_T_DEFINED
#define _IN_PORT_T_DEFINED
typedef unsigned short in_port_t;
#endif

#ifndef _IN_ADDR_T_DEFINED
#define _IN_ADDR_T_DEFINED
typedef uint32_t in_addr_t;
#endif

/* 这几个 IPPROTO_* 其实 Winsock 也有，但个别老版本没定义，补一下更保险 */
#ifndef IPPROTO_IP
#define IPPROTO_IP 0
#endif
#ifndef IPPROTO_TCP
#define IPPROTO_TCP 6
#endif
#ifndef IPPROTO_UDP
#define IPPROTO_UDP 17
#endif

#ifndef INADDR_LOOPBACK
#define INADDR_LOOPBACK ((u_long)0x7f000001UL)
#endif

#endif /* CLANGD_SHIM_NETINET_IN_H */
