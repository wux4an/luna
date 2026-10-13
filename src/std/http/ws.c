/*
 *  _______________________________________
 * / luna/src/std/http/ws.c                \
 * |                                       |
 * | @std.http core: WebSocket masking and |
 * | UTF-8                                 |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"

#include <stdint.h>
#include <string.h>

/* @std.http.native.ws: WebSocket's byte work (RFC 6455): masking a payload
 * with its 4-byte key, and checking that a text message is UTF-8. Framing,
 * control frames and compression are internal/ws.lua's. */

/* mask(data, key) -> data XOR the repeated key (masking and unmasking). */
static int ws_mask(lua_State *L) {
    size_t length, key_length;
    const unsigned char *data = (const unsigned char *)luaL_checklstring(L, 1, &length);
    const unsigned char *key = (const unsigned char *)luaL_checklstring(L, 2, &key_length);
    luaL_argcheck(L, key_length == 4, 2, "a 4-byte key expected");
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    size_t i = 0;
    while (i < length) {
        char *out = luaL_prepbuffer(&b);
        size_t n = length - i < LUAL_BUFFERSIZE ? length - i : LUAL_BUFFERSIZE;
        for (size_t k = 0; k < n; ++k)
            out[k] = (char)(data[i + k] ^ key[(i + k) & 3]);
        luaL_addsize(&b, n);
        i += n;
    }
    luaL_pushresult(&b);
    return 1;
}

/* utf8(s) -> whether s is well-formed UTF-8 (no overlong forms, no
 * surrogates, nothing past U+10FFFF). */
static int ws_utf8(lua_State *L) {
    size_t length;
    const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &length);
    size_t i = 0;
    while (i < length) {
        unsigned char c = s[i];
        if (c < 0x80) {
            i++;
            continue;
        }
        size_t n;
        uint32_t cp;
        if (c >= 0xC2 && c <= 0xDF) {
            n = 1;
            cp = c & 0x1F;
        } else if (c >= 0xE0 && c <= 0xEF) {
            n = 2;
            cp = c & 0x0F;
        } else if (c >= 0xF0 && c <= 0xF4) {
            n = 3;
            cp = c & 0x07;
        } else {
            lua_pushboolean(L, 0);
            return 1;
        }
        if (i + n >= length) { /* the sequence is cut short */
            lua_pushboolean(L, 0);
            return 1;
        }
        for (size_t k = 1; k <= n; ++k) {
            unsigned char d = s[i + k];
            if ((d & 0xC0) != 0x80) {
                lua_pushboolean(L, 0);
                return 1;
            }
            cp = (cp << 6) | (d & 0x3F);
        }
        if ((n == 2 && cp < 0x800) || (n == 3 && (cp < 0x10000 || cp > 0x10FFFF)) || (cp >= 0xD800 && cp <= 0xDFFF)) {
            lua_pushboolean(L, 0);
            return 1;
        }
        i += n + 1;
    }
    lua_pushboolean(L, 1);
    return 1;
}

int luaopen_std_http_native_ws(lua_State *L) {
    static const luaL_Reg functions[] = {{"mask", ws_mask}, {"utf8", ws_utf8}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
