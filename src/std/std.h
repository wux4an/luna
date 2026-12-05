/*
 *  ___________________________
 * / luna/src/std/std.h        \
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

#ifndef LUNA_STD_H
#define LUNA_STD_H

#include "lua.h"

/* Registers the `@std.*` modules in package.preload, native and Lua (docs/
 * specs/std.md): they load with require("@std.<name>"). The runtime adds
 * the `std.<name>` alias (src/runtime/runtime.c). */
void luna_std_preload(lua_State *L);

/* Native modules and the cores of mixed ones (luaopen_std_<name>_native):
 * src/std/<name>/native.c. */
int luaopen_std_async_native(lua_State *L);
int luaopen_std_net_native(lua_State *L);
int luaopen_std_bit(lua_State *L);
int luaopen_std_bytes_native(lua_State *L);
int luaopen_std_cc(lua_State *L);
int luaopen_std_compress_native(lua_State *L);
int luaopen_std_compress_native_brotli(lua_State *L); /* parts of the core: src/std/compress/<library>.c */
int luaopen_std_compress_native_zlib(lua_State *L);
int luaopen_std_compress_native_zstd(lua_State *L);
int luaopen_std_crypto_native(lua_State *L);
int luaopen_std_crypto_native_tls(lua_State *L); /* a part of the core: src/std/crypto/tls.c */
int luaopen_std_datetime_native(lua_State *L);
int luaopen_std_embed(lua_State *L);
int luaopen_std_encoding_native(lua_State *L);
int luaopen_std_env_native(lua_State *L);
int luaopen_std_hash_native(lua_State *L);
int luaopen_std_html_native(lua_State *L);
int luaopen_std_http_native(lua_State *L);
int luaopen_std_http_native_h1(lua_State *L); /* parts of the core: src/std/http/<part>.c */
int luaopen_std_http_native_h2(lua_State *L);
int luaopen_std_http_native_psl(lua_State *L);
int luaopen_std_http_native_ws(lua_State *L);
int luaopen_std_int64(lua_State *L);
int luaopen_std_fs_native(lua_State *L);
int luaopen_std_json_native(lua_State *L);
int luaopen_std_markdown_native(lua_State *L);
int luaopen_std_mime_native(lua_State *L);
int luaopen_std_pattern_native(lua_State *L);
int luaopen_std_peg_native(lua_State *L);
int luaopen_std_process_native(lua_State *L);
int luaopen_std_random_native(lua_State *L);
int luaopen_std_regex_native(lua_State *L);
int luaopen_std_sandbox_native(lua_State *L);
int luaopen_std_signal_native(lua_State *L);
int luaopen_std_sqlite_native(lua_State *L);
int luaopen_std_template_native(lua_State *L);
int luaopen_std_time_native(lua_State *L);
int luaopen_std_toml_native(lua_State *L);
int luaopen_std_tty_native(lua_State *L);
int luaopen_std_utf8_native(lua_State *L);
int luaopen_std_xml_native(lua_State *L);
int luaopen_std_yaml_native(lua_State *L);

#endif
