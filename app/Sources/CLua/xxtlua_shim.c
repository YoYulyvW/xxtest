#include "xxtlua_shim.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

static xxtlua_output_fn g_output = NULL;

void xxtlua_set_output(xxtlua_output_fn fn) {
    g_output = fn;
}

lua_State *xxtlua_newstate(void) {
    lua_State *L = luaL_newstate();
    if (L) {
        luaL_openlibs(L);
    }
    return L;
}

void xxtlua_close(lua_State *L) {
    if (L) {
        lua_close(L);
    }
}

/// print 的实现：把参数用 tab 拼起来，回调给 Swift。
static int l_print(lua_State *L) {
    /* C 函数的栈顶就是最后一个参数，gettop 返回的就是参数个数 */
    int nargs = lua_gettop(L);
    if (nargs < 0) nargs = 0;
    char buf[4096];
    size_t used = 0;
    buf[0] = '\0';

    for (int i = 1; i <= nargs; i++) {
        if (lua_type(L, i) == LUA_TSTRING) {
            const char *s = lua_tostring(L, i);
            if (!s) s = "";
            size_t len = strlen(s);
            if (used + len + 2 >= sizeof(buf)) len = sizeof(buf) - used - 3;
            memcpy(buf + used, s, len);
            used += len;
            if (i < nargs) {
                buf[used++] = '\t';
            }
        } else {
            /* 非字符串参数用 tostring2 */
            lua_pushvalue(L, i);
            lua_tolstring(L, -1, NULL);
            const char *s = lua_tostring(L, -1);
            if (s) {
                size_t len = strlen(s);
                if (used + len + 2 >= sizeof(buf)) len = sizeof(buf) - used - 3;
                memcpy(buf + used, s, len);
                used += len;
                if (i < nargs) {
                    buf[used++] = '\t';
                }
            }
            lua_pop(L, 1);
        }
    }
    buf[used] = '\0';

    if (g_output) {
        g_output(buf);
    }
    return 0;
}

void xxtlua_register_print(lua_State *L) {
    lua_pushcfunction(L, l_print);
    lua_setglobal(L, "print");
}

static void copy_message(lua_State *L, char *out_message, size_t out_message_size) {
    const char *msg = lua_tostring(L, -1);
    if (!msg) msg = "unknown error";
    if (!out_message || out_message_size == 0) return;
    strncpy(out_message, msg, out_message_size - 1);
    out_message[out_message_size - 1] = '\0';
}

int xxtlua_run(lua_State *L,
               const char *source,
               size_t source_len,
               const char *chunk_name,
               char *out_message,
               size_t out_message_size) {
    if (!L) {
        if (out_message && out_message_size) {
            snprintf(out_message, out_message_size, "lua state is null");
        }
        return -1;
    }

    xxtlua_register_print(L);

    /* 设置 arg 表 */
    lua_newtable(L);
    lua_setglobal(L, "arg");

    if (luaL_loadbuffer(L, source, source_len, chunk_name) != 0) {
        copy_message(L, out_message, out_message_size);
        lua_pop(L, 1);
        return 1;
    }

    if (lua_pcall(L, 0, 0, 0) != 0) {
        copy_message(L, out_message, out_message_size);
        lua_pop(L, 1);
        return 2;
    }

    if (out_message && out_message_size) {
        out_message[0] = '\0';
    }
    return 0;
}
