/*
 *  ____________________________
 * / luna/src/runtime/runtime.c \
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

#include "runtime.h"

#include "lauxlib.h"
#include "lualib.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

/* Adds a traceback to the error message, like lua.c. */
static int traceback(lua_State *L) {
    lua_getfield(L, LUA_GLOBALSINDEX, "debug");
    lua_getfield(L, -1, "traceback");
    lua_pushvalue(L, 1);
    lua_pushinteger(L, 2);
    lua_call(L, 2, 1);
    return 1;
}

/* Loader of the std.X alias: delegates to require("@std.X") (name in the
 * upvalue), so both names return the same table. */
static int require_std_alias(lua_State *L) {
    lua_getglobal(L, "require");
    lua_pushvalue(L, lua_upvalueindex(1));
    lua_call(L, 1, 1);
    return 1;
}

/* For each @std.X in package.preload, registers std.X (docs/specs/std.md).
 * The internal cores of mixed modules (@std.X.native) get no alias. The
 * names are collected first: adding keys during lua_next is not valid. */
static void add_std_aliases(lua_State *L) {
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    lua_newtable(L);
    int count = 0;
    lua_pushnil(L);
    while (lua_next(L, -3) != 0) {
        lua_pop(L, 1);
        if (lua_type(L, -1) == LUA_TSTRING && strncmp(lua_tostring(L, -1), "@std.", 5) == 0 &&
            !strchr(lua_tostring(L, -1) + 5, '.')) {
            lua_pushvalue(L, -1);
            lua_rawseti(L, -3, ++count);
        }
    }
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, -1, i);
        lua_pushstring(L, lua_tostring(L, -1) + 1); /* "std.X" */
        lua_insert(L, -2);
        lua_pushcclosure(L, require_std_alias, 1);
        lua_setfield(L, -4, lua_tostring(L, -2));
        lua_pop(L, 1);
    }
    lua_pop(L, 3);
}

/* --- Source files with root-relative chunknames ------------------------------- */

char *luna_runtime_find_root(const char *dir) {
    size_t len = strlen(dir);
    char *current = malloc(len + sizeof("/Luna.toml"));
    if (!current)
        return NULL;
    memcpy(current, dir, len + 1);
    for (;;) {
        struct stat info;
        size_t n = strlen(current);
        strcpy(current + n, n > 1 ? "/Luna.toml" : "Luna.toml");
        int found = stat(current, &info) == 0 && S_ISREG(info.st_mode);
        current[n] = '\0';
        if (found)
            return current;
        char *slash = strrchr(current, '/');
        if (!slash || n <= 1)
            break;
        if (slash == current)
            current[1] = '\0'; /* the parent is "/" */
        else
            *slash = '\0';
    }
    free(current);
    return NULL;
}

static const char *relative_to(const char *root, const char *path) {
    size_t n = strlen(root);
    if (n == 1 && root[0] == '/')
        return path[0] == '/' ? path + 1 : path;
    if (strncmp(path, root, n) == 0 && path[n] == '/')
        return path + n + 1;
    return path;
}

/* --- Load trace ------------------------------------------------------------------- */

static int trace_fd = -1;

static void trace_begin(void) {
    const char *file = getenv("LUNA_TRACE");
    if (file && *file)
        trace_fd = open(file, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    /* Not for the programs this one starts. */
    unsetenv("LUNA_TRACE");
}

void luna_runtime_trace(const char *path) {
    if (trace_fd < 0)
        return;
    char *absolute = path[0] == '/' ? NULL : realpath(path, NULL);
    const char *name = absolute ? absolute : path;
    size_t size = strlen(name);
    char *line = malloc(size + 2);
    if (line) {
        memcpy(line, name, size);
        line[size] = '\n';
        /* One write per line: with O_APPEND, lines never interleave. */
        ssize_t written = write(trace_fd, line, size + 1);
        (void)written;
        free(line);
    }
    free(absolute);
}

int luna_runtime_load_file(lua_State *L, const char *root, const char *path) {
    luna_runtime_trace(path); /* watched even if it fails to load: fixing it reruns */
    FILE *file = fopen(path, "rb");
    if (!file) {
        lua_pushfstring(L, "cannot open %s: %s", path, strerror(errno));
        return LUA_ERRFILE;
    }
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    char chunk[LUAL_BUFFERSIZE];
    size_t n;
    while ((n = fread(chunk, 1, sizeof(chunk), file)) > 0)
        luaL_addlstring(&b, chunk, n);
    int error = ferror(file);
    fclose(file);
    luaL_pushresult(&b);
    if (error) {
        lua_pop(L, 1);
        lua_pushfstring(L, "cannot read %s", path);
        return LUA_ERRFILE;
    }
    size_t size;
    const char *text = lua_tolstring(L, -1, &size);
    /* Like luaL_loadfile: a first line starting with '#' (a shebang) is
     * skipped, keeping its newline so line numbers do not move. */
    const char *start = text;
    if (size > 0 && text[0] == '#')
        while (start < text + size && *start != '\n')
            ++start;
    lua_pushfstring(L, "@%s", relative_to(root, path));
    int status = luaL_loadbuffer(L, start, (size_t)(text + size - start), lua_tostring(L, -1));
    lua_remove(L, -2); /* chunkname */
    lua_remove(L, -2); /* text */
    return status;
}

/* package.loaders[2] replacement: the standard Lua searcher, but loading
 * with root-relative chunknames (root in the upvalue). */
static int search_module(lua_State *L) {
    const char *name = luaL_checkstring(L, 1);
    const char *root = lua_tostring(L, lua_upvalueindex(1));
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "path");
    const char *path = lua_tostring(L, -1);
    if (!path)
        return luaL_error(L, "package.path must be a string");
    const char *module = luaL_gsub(L, name, ".", "/");
    lua_pushliteral(L, ""); /* the "no file" message */
    const char *template = path;
    while (*template) {
        const char *end = strchr(template, ';');
        size_t len = end ? (size_t)(end - template) : strlen(template);
        if (len > 0) {
            lua_pushlstring(L, template, len);
            const char *file = luaL_gsub(L, lua_tostring(L, -1), "?", module);
            FILE *probe = fopen(file, "rb");
            if (probe) {
                fclose(probe);
                if (luna_runtime_load_file(L, root, file) != 0)
                    return luaL_error(L, "error loading module '%s' from file '%s':\n\t%s", name, file,
                                      lua_tostring(L, -1));
                return 1;
            }
            lua_pushfstring(L, "\n\tno file '%s'", file);
            lua_remove(L, -2); /* file */
            lua_remove(L, -2); /* template */
            lua_concat(L, 2);
        }
        template += len + (end ? 1 : 0);
        if (!end)
            break;
    }
    return 1;
}

void luna_runtime_use_root(lua_State *L, const char *root, const char *dir) {
    lua_getglobal(L, "package");
    lua_pushfstring(L, "%s/?.lua;%s/lib/?.lua", dir, dir);
    lua_setfield(L, -2, "path");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "cpath");
    lua_getfield(L, -1, "loaders");
    lua_pushstring(L, root);
    lua_pushcclosure(L, search_module, 1);
    lua_rawseti(L, -2, 2);
    lua_pop(L, 2);
    lua_pushstring(L, root);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_ROOT_REGISTRY_KEY);
}

int luna_runtime_main(const char *progname, int argc, const char **argv,
                      luna_preload_fn preload, luna_load_fn load, void *data) {
    trace_begin();
    lua_State *L = luaL_newstate();
    if (!L) {
        fprintf(stderr, "%s: out of memory for the Lua state\n", progname);
        return 1;
    }
    luaL_openlibs(L);
    if (preload)
        preload(L);
    add_std_aliases(L);

    lua_createtable(L, argc - 1, 1);
    for (int i = 0; i < argc; ++i) {
        lua_pushstring(L, argv[i]);
        lua_rawseti(L, -2, i);
    }
    lua_setglobal(L, "arg");

    lua_pushcfunction(L, traceback);
    int status = load(L, data);
    if (status == 0) {
        for (int i = 1; i < argc; ++i)
            lua_pushstring(L, argv[i]);
        status = lua_pcall(L, argc - 1, 0, 1);
    }
    if (status != 0) {
        const char *message = lua_tostring(L, -1);
        fprintf(stderr, "%s: %s\n", progname, message ? message : "(error without a message)");
    }
    lua_close(L);
    return status == 0 ? 0 : 1;
}

/* The binary's modules: luna_runtime_bundle_main sets them before starting
 * (the preload callback receives no data). */
static const struct luna_bundle_module *bundle_modules;
static size_t bundle_count;
static const struct luna_bundle_native *bundle_natives;
static size_t bundle_native_count;
static const struct luna_bundle_embed *bundle_embeds;
static size_t bundle_embed_count;

/* package.preload loader: like `luna run`, it runs the chunk with the
 * module name as argument and returns its result. */
static int require_bundled(lua_State *L) {
    const struct luna_bundle_module *m = (const struct luna_bundle_module *)lua_touserdata(L, lua_upvalueindex(1));
    if (luaL_loadbuffer(L, (const char *)m->bytecode, m->size, m->chunkname) != 0)
        return lua_error(L);
    lua_pushstring(L, m->name);
    lua_call(L, 1, 1);
    return 1;
}

static void preload_bundle(lua_State *L) {
    lua_getglobal(L, "package");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "path");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "cpath");
    lua_getfield(L, -1, "preload");
    for (size_t i = 0; i < bundle_count; ++i) {
        lua_pushlightuserdata(L, (void *)&bundle_modules[i]);
        lua_pushcclosure(L, require_bundled, 1);
        lua_setfield(L, -2, bundle_modules[i].name);
    }
    for (size_t i = 0; i < bundle_native_count; ++i) {
        lua_pushcfunction(L, bundle_natives[i].open);
        lua_setfield(L, -2, bundle_natives[i].name);
    }
    lua_pop(L, 2);
    lua_pushlightuserdata(L, (void *)bundle_embeds);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_EMBED_REGISTRY_KEY);
    lua_pushinteger(L, (lua_Integer)bundle_embed_count);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_EMBED_REGISTRY_KEY ".count");
}

static int load_entry(lua_State *L, void *data) {
    const struct luna_bundle_module *entry = (const struct luna_bundle_module *)data;
    return luaL_loadbuffer(L, (const char *)entry->bytecode, entry->size, entry->chunkname);
}

int luna_runtime_bundle_main(int argc, const char **argv,
                             const struct luna_bundle_module *entry,
                             const struct luna_bundle_module *modules, size_t count,
                             const struct luna_bundle_native *natives, size_t native_count,
                             const struct luna_bundle_embed *embeds, size_t embed_count) {
    bundle_modules = modules;
    bundle_count = count;
    bundle_natives = natives;
    bundle_native_count = native_count;
    bundle_embeds = embeds;
    bundle_embed_count = embed_count;
    const char *slash = strrchr(argv[0], '/');
    const char *progname = slash ? slash + 1 : argv[0];
    return luna_runtime_main(progname, argc, argv, preload_bundle, load_entry, (void *)entry);
}
