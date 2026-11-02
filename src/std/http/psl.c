/*
 *  ________________________________________
 * / luna/src/std/http/psl.c                \
 * |                                        |
 * | @std.http core: the Public Suffix List |
 * |                                        |
 * | License: MPL 2.0                       |
 * |                                        |
 * \ Copyright (c) 2026 wux4an              /
 *  ----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"
#include "psl.h"

#include <string.h>

/* @std.http.native.psl: the Public Suffix List (internals/specs/std-http.md),
 * for @std.http.jar: a cookie may not name a public suffix as its domain.
 * The table is generated at build time (scripts/xmake/psl.lua). */

/* The kinds of `rule` (length bytes), or 0. */
static int psl_find(const char *rule, size_t length) {
    int low = 0, high = PSL_COUNT - 1;
    while (low <= high) {
        int mid = (low + high) / 2;
        const PslRule *r = &psl_rules[mid];
        size_t n = r->length < length ? r->length : length;
        int cmp = memcmp(psl_blob + r->offset, rule, n);
        if (cmp == 0)
            cmp = r->length < length ? -1 : r->length > length ? 1 : 0;
        if (cmp == 0)
            return r->kinds;
        if (cmp < 0)
            low = mid + 1;
        else
            high = mid - 1;
    }
    return 0;
}

/* suffix_labels(host) -> how many labels of `host` (lowercase, its labels
 * in UTF-8, without a trailing dot) are its public suffix: the prevailing
 * rule's (an exception's minus one, else the longest match, a wildcard
 * counting one label more; "*" when none matches). */
static int psl_suffix_labels(lua_State *L) {
    size_t length;
    const char *host = luaL_checklstring(L, 1, &length);
    int labels = 1;
    for (size_t i = 0; i < length; ++i)
        labels += host[i] == '.';
    int best = 1;
    /* Each suffix of the host, longest first: label k starts at starts[k]. */
    size_t start = 0;
    for (int k = 0; k < labels; ++k) {
        int count = labels - k; /* labels in host[start..] */
        int kinds = psl_find(host + start, length - start);
        if (kinds & PSL_EXCEPTION) {
            lua_pushinteger(L, count - 1);
            return 1;
        }
        if ((kinds & PSL_NORMAL) && count > best)
            best = count;
        if ((kinds & PSL_WILDCARD) && k > 0 && count + 1 > best)
            best = count + 1;
        const char *dot = memchr(host + start, '.', length - start);
        if (!dot)
            break;
        start = (size_t)(dot - host) + 1;
    }
    lua_pushinteger(L, best);
    return 1;
}

int luaopen_std_http_native_psl(lua_State *L) {
    static const luaL_Reg functions[] = {{"suffix_labels", psl_suffix_labels}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
