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

/* Lua modules embedded in luna as source: the internal `luna.*` ones (the
 * `luna build` pipeline, src/cmd/build/) and the `@std.*` ones written in Lua
 * (src/std/<name>/<name>.lua). xmake generates the table
 * (scripts/xmake/embed_lua.lua), sorted by name, and it ends with an
 * entry whose name is NULL. */
struct luna_embedded_lua {
    const char *name;      /* name for require: "luna.cmd.build.cli", "@std.test" */
    const char *chunkname; /* "@src/cmd/build/cli.lua", "@std/test.lua": tracebacks */
    const unsigned char *data;
    size_t size;
};

extern const struct luna_embedded_lua luna_embedded_lua[];

#endif
