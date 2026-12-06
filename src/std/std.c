/*
 *  ___________________________
 * / luna/src/std/std.c        \
 * |                           |
 * | @std module registry      |
 * |                           |
 * | License: MPL 2.0          |
 * |                           |
 * \ Copyright (c) 2026 wux4an /
 *  ---------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "core/embedded.h"
#include "runtime/runtime.h"

#include "lauxlib.h"

#include <string.h>

/* package.preload loader for an embedded Lua module (its entry is the
 * upvalue): like require, it calls the chunk with the module name. */
static int require_embedded(lua_State *L) {
    const struct luna_embedded_lua *m = (const struct luna_embedded_lua *)lua_touserdata(L, lua_upvalueindex(1));
    luna_runtime_reach_module(m->name);
    if (luaL_loadbuffer(L, (const char *)m->data, m->size, m->chunkname) != 0)
        return lua_error(L);
    lua_pushstring(L, m->name);
    lua_call(L, 1, 1);
    return 1;
}

/* package.preload loader of a native module (its entry is the upvalue): says it was opened, for the
 * tests' reach record (internals/specs/test-selection.md), then opens it. */
static int open_native(lua_State *L) {
    const luaL_Reg *m = (const luaL_Reg *)lua_touserdata(L, lua_upvalueindex(1));
    luna_runtime_reach_native(m->name);
    return m->func(L);
}

void luna_std_preload(lua_State *L) {
    static const luaL_Reg natives[] = {
        {"@std.async.native", luaopen_std_async_native},
        {"@std.net.native", luaopen_std_net_native},
        {"@std.bit", luaopen_std_bit},
        {"@std.bytes.native", luaopen_std_bytes_native},
        {"@std.cc", luaopen_std_cc},
        {"@std.compress.native", luaopen_std_compress_native},
        {"@std.compress.native.brotli", luaopen_std_compress_native_brotli},
        {"@std.compress.native.zlib", luaopen_std_compress_native_zlib},
        {"@std.compress.native.zstd", luaopen_std_compress_native_zstd},
        {"@std.crypto.native", luaopen_std_crypto_native},
        {"@std.crypto.native.tls", luaopen_std_crypto_native_tls},
        {"@std.datetime.native", luaopen_std_datetime_native},
        {"@std.embed", luaopen_std_embed},
        {"@std.encoding.native", luaopen_std_encoding_native},
        {"@std.env.native", luaopen_std_env_native},
        {"@std.hash.native", luaopen_std_hash_native},
        {"@std.html.native", luaopen_std_html_native},
        {"@std.http.native", luaopen_std_http_native},
        {"@std.http.native.h1", luaopen_std_http_native_h1},
        {"@std.http.native.h2", luaopen_std_http_native_h2},
        {"@std.http.native.psl", luaopen_std_http_native_psl},
        {"@std.http.native.ws", luaopen_std_http_native_ws},
        {"@std.int64", luaopen_std_int64},
        {"@std.fs.native", luaopen_std_fs_native},
        {"@std.json.native", luaopen_std_json_native},
        {"@std.markdown.native", luaopen_std_markdown_native},
        {"@std.mime.native", luaopen_std_mime_native},
        {"@std.pattern.native", luaopen_std_pattern_native},
        {"@std.peg.native", luaopen_std_peg_native},
        {"@std.process.native", luaopen_std_process_native},
        {"@std.random.native", luaopen_std_random_native},
        {"@std.regex.native", luaopen_std_regex_native},
        {"@std.sandbox.native", luaopen_std_sandbox_native},
        {"@std.signal.native", luaopen_std_signal_native},
        {"@std.sqlite.native", luaopen_std_sqlite_native},
        {"@std.template.native", luaopen_std_template_native},
        {"@std.time.native", luaopen_std_time_native},
        {"@std.toml.native", luaopen_std_toml_native},
        {"@std.tty.native", luaopen_std_tty_native},
        {"@std.utf8.native", luaopen_std_utf8_native},
        {"@std.xml.native", luaopen_std_xml_native},
        {"@std.yaml.native", luaopen_std_yaml_native},
        {NULL, NULL},
    };
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    for (const luaL_Reg *m = natives; m->name; ++m) {
        lua_pushlightuserdata(L, (void *)m);
        lua_pushcclosure(L, open_native, 1);
        lua_setfield(L, -2, m->name);
    }
    for (const struct luna_embedded_lua *m = luna_embedded_lua; m->name; ++m) {
        if (strncmp(m->name, "@std.", 5) != 0)
            continue;
        lua_pushlightuserdata(L, (void *)m);
        lua_pushcclosure(L, require_embedded, 1);
        lua_setfield(L, -2, m->name);
    }
    lua_pop(L, 2);
}
