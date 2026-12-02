/* clangd 专用的 POSIX 兼容声明（LSP only）
 *
 * 只补“Linux 上一定有、Windows 上一定没有”的少数函数声明，让 clangd 不要把它们
 * 报成 implicit function declaration。仅做声明，不提供实现，也不改变真实编译。
 *
 * 由 lang-cpp.lua 通过 -include 传给 clangd（见 clangd-include/README.md）。
 */
#ifndef CLANGD_COMPAT_H
#define CLANGD_COMPAT_H

/* glibc 的 <strings.h> 里声明了这两个（现在算过时接口，但老代码很常见）。
 * 这里只声明，类型用编译器内建的 __SIZE_TYPE__，不依赖任何系统头文件。 */
#ifdef __cplusplus
extern "C" {
#endif

void bzero(void *dest, __SIZE_TYPE__ len);
void bcopy(const void *src, void *dest, __SIZE_TYPE__ len);

#ifdef __cplusplus
}
#endif

#endif /* CLANGD_COMPAT_H */
