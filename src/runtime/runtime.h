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
 * "<progname>: <message>" with a traceback, or handed to the reporter
 * (luna_runtime_set_reporter). Returns the exit code. */
int luna_runtime_main(const char *progname, int argc, const char **argv,
                      luna_preload_fn preload, luna_load_fn load, void *data);

/* An error reporter (internals/specs/luna-lint.md): given the program's error
 * (the message with its traceback), whether it came while loading the
 * chunk (a syntax error) or while running it, and the program's root
 * (registry["luna.root"], or NULL), it prints the error itself and returns
 * non-zero; zero lets the runtime print it as usual. luna sets one for
 * `luna run`; built binaries have none. */
typedef int (*luna_error_reporter)(const char *progname, const char *message, int while_loading,
                                   const char *root);
void luna_runtime_set_reporter(luna_error_reporter reporter);

/* registry[LUNA_STATE_FACTORY_KEY]: a light userdata to a struct
 * luna_state_factory, for @std.async's threads. `make(from)` returns a new
 * state set up as the program's state `from` (libs, preload, std.X
 * aliases, package.path, root), or NULL; it runs in the thread that owns
 * `from`. @std.async declares the same struct: it does not include this
 * header. */
#define LUNA_STATE_FACTORY_KEY "luna.new_state"

struct luna_state_factory {
    lua_State *(*make)(lua_State *from);
};

/* --- Source files (luna run, luna test) -------------------------------------
 * Chunknames are relative to the project root, or to the entry's directory
 * for a single file, so errors and @std.embed keys do not depend on the
 * current directory (internals/specs/project.md). */

/* Registry key with the root (a string) while running sources. */
#define LUNA_ROOT_REGISTRY_KEY "luna.root"

/* The nearest directory, from `dir` (absolute) upwards, that holds a
 * Luna.toml, or NULL. The result is malloc'd. */
char *luna_runtime_find_root(const char *dir);

/* Does a relative path hold a whole `..` component (`..`, `../x`, `x/../y`, `x/..`)? A name that only
 * contains two dots (`a..b`) is an ordinary one. Used for the lines of `.luna/deps/path` and the
 * entries of the mirror's stamp. */
static inline int luna_path_has_parent(const char *path) {
    for (const char *p = path; *p;) {
        const char *end = p;
        while (*end && *end != '/')
            ++end;
        if (end - p == 2 && p[0] == '.' && p[1] == '.')
            return 1;
        p = *end ? end + 1 : end;
    }
    return 0;
}

/* Modules are looked up in `dir`/?.lua and `dir`/lib/?.lua (absolute) and
 * loaded with chunknames relative to `root`; cpath is emptied and the root
 * is stored in the registry. */
void luna_runtime_use_root(lua_State *L, const char *root, const char *dir);

/* The load trace (internals/specs/run-watch.md): luna_runtime_main reads and
 * unsets LUNA_TRACE; then every file loaded from disk is appended to the
 * file it names, one absolute path per line, as it is loaded. Binaries
 * never start it, so luna_runtime_trace does nothing there. */
void luna_runtime_trace(const char *path);

/* The reach record (internals/specs/test-selection.md): with LUNA_REACH=<dir> luna's frontend keeps
 * what the process used and appends it to <dir>/reach at exit. The trace above feeds it the files
 * loaded from disk; the embedded Lua modules and the native ones say their names here. Both do
 * nothing when it is not recording (and in every built program). */
void luna_runtime_reach_module(const char *name);
void luna_runtime_reach_native(const char *name);
void luna_runtime_reach_reset(const char *command); /* where the program starts: see runtime.c */

/* Loads the file at `path` (absolute) with a chunkname relative to `root`.
 * Like luaL_loadfile: 0 with the function on top, or an error code with the
 * message on top. */
int luna_runtime_load_file(lua_State *L, const char *root, const char *path);

/* A chunk embedded in a `luna build` binary. */
struct luna_bundle_module {
    const char *name;      /* name for require (NULL for the entry) */
    const char *chunkname; /* "@path.lua", same as in `luna run` */
    const unsigned char *bytecode;
    size_t size;
};

/* A native @std module linked into a binary (internals/specs/std.md). */
struct luna_bundle_native {
    const char *name; /* "@std.json" */
    lua_CFunction open; /* luaopen_std_json */
};

/* A file embedded by an @std.embed declaration (internals/specs/std-embed.md). */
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
