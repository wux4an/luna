/*
 *  ____________________________
 * / luna/src/core/embedded.h   \
 * |                            |
 * | Embedded Lua modules table |
 * |                            |
 * | License: MPL 2.0           |
 * |                            |
 * \ Copyright (c) 2026 wux4an  /
 *  ----------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_CORE_EMBEDDED_H
#define LUNA_CORE_EMBEDDED_H

#include <stddef.h>

/* Lua modules embedded in luna as source (today: the `luna build`
 * pipeline, the .lua files of src/build/). xmake generates the table
 * (scripts/xmake/embed_lua.lua) and it ends with an entry whose name is NULL. */
struct luna_embedded_lua {
    const char *name;      /* name for require: "luna.build.cli" */
    const char *chunkname; /* "@src/build/cli.lua", for tracebacks */
    const unsigned char *data;
    size_t size;
};

extern const struct luna_embedded_lua luna_embedded_lua[];

#endif
