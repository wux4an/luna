/*
 *  ____________________________
 * / luna/src/runtime/runtime.h \
 * |                            |
 * | Shared runtime entry       |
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

#ifndef LUNA_RUNTIME_H
#define LUNA_RUNTIME_H

#include "lua.h"

#include <stddef.h>

/* Common entry of `luna run` and of `luna build` binaries: same state,
 * same `arg` table, same traceback and same exit code. It is also
 * compiled per target from lib/luna/runtime/, so it depends on nothing
 * outside Lua. */

/* Registers modules in package.preload (e.g. @std in `luna run`). */
typedef void (*luna_preload_fn)(lua_State *L);

/* Leaves the main chunk on top of the stack. Non-zero on failure, with the
 * error message on top. */
typedef int (*luna_load_fn)(lua_State *L, void *data);

/* Creates the state, opens the standard libs, applies `preload`, builds
 * `arg` (arg[0] = argv[0], arg[i] = argv[i]), loads the chunk with `load`
 * and runs it with argv[1..] as `...`. Errors are printed to stderr as
 * "<progname>: <message>" with a traceback. Returns the exit code. */
int luna_runtime_main(const char *progname, int argc, const char **argv,
                      luna_preload_fn preload, luna_load_fn load, void *data);

/* A chunk embedded in a `luna build` binary. */
struct luna_bundle_module {
    const char *name;      /* name for require (NULL for the entry) */
    const char *chunkname; /* "@path.lua", same as in `luna run` */
    const unsigned char *bytecode;
    size_t size;
};

/* A native @std module linked into a binary (docs/specs/std.md). */
struct luna_bundle_native {
    const char *name; /* "@std.json" */
    lua_CFunction open; /* luaopen_std_json */
};

/* A file embedded by an @std.embed declaration (docs/specs/std-embed.md). */
struct luna_bundle_embed_file {
    const char *path; /* as matched, relative to the declaring file's directory */
    const unsigned char *data;
    size_t size;
};

/* An @std.embed declaration found by `luna build`: the chunkname of the
 * declaring file and its patterns joined by '\n' identify it at runtime. */
struct luna_bundle_embed {
    const char *chunkname;
    const char *patterns;
    const struct luna_bundle_embed_file *files;
    size_t count;
};

/* Registry key under which binaries store their embed table (a light
 * userdata to `struct luna_bundle_embed[]`, plus "<key>.count"). Its
 * presence tells @std.embed that it runs in a binary. */
#define LUNA_EMBED_REGISTRY_KEY "luna.embed"

/* main() of `luna build` binaries: registers `modules` and `natives` in
 * package.preload, stores `embeds` in the registry, leaves package.path and
 * cpath empty (nothing is looked up on disk) and runs `entry` as `luna run`
 * would run the script. Errors are prefixed with the program name. */
int luna_runtime_bundle_main(int argc, const char **argv,
                             const struct luna_bundle_module *entry,
                             const struct luna_bundle_module *modules, size_t count,
                             const struct luna_bundle_native *natives, size_t native_count,
                             const struct luna_bundle_embed *embeds, size_t embed_count);

#endif
