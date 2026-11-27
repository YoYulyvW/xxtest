#ifndef XXTLUA_SHIM_H
#define XXTLUA_SHIM_H

#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Lua 输出回调。由 Swift 侧设置。
typedef void (*xxtlua_output_fn)(const char *line);

/// 设置输出回调。
void xxtlua_set_output(xxtlua_output_fn fn);  // fn 可传 NULL

/// 创建一个新的 lua_State，已打开标准库。
lua_State *xxtlua_newstate(void);

/// 关闭 lua_State。
void xxtlua_close(lua_State *L);

/// 执行一段源码。
/// 返回 0 成功；非 0 表示出错，错误信息在 out_message 指向的缓冲里。
int xxtlua_run(lua_State *L,
               const char *source,
               size_t source_len,
               const char *chunk_name,
               char *out_message,
               size_t out_message_size);

/// 注册全局函数 table：把若干 "name" -> lua 函数，压进 _G。
void xxtlua_register_print(lua_State *L);

#ifdef __cplusplus
}
#endif

#endif
