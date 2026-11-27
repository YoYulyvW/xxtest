//
//  XXTouchReplica-Bridging-Header.h
//
//  把 Lua 5.3.6 的 C API 暴露给 Swift。
//  构建脚本用 -import-objc-header 传入这个文件。
//

#include "xxtlua_shim.h"
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"
