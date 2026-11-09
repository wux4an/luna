/*
 *  _____________________________________
 * / luna/src/std/embed/native.c         \
 * |                                     |
 * | @std.embed: files declared in code, |
 * | embedded by luna build              |
 * |                                     |
 * | License: MPL 2.0                    |
 * |                                     |
 * \ Copyright (c) 2026 wux4an           /
 *  -------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"
#include "std/errors.h"

#include "match.h"
#include "runtime/runtime.h"

#include "lauxlib.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

/* A file of an embedded file system: in a binary `data` points into the
 * executable; under `luna run` it is NULL and the file is read from disk. */
typedef struct {
    char *path;
    size_t size;
    const unsigned char *data;
} Entry;

typedef struct {
    Entry *entries; /* sorted by path */
    size_t count;
    char *dir; /* directory of the declaring file (disk mode), else NULL */
} Fs;

#define FS_TYPE "std.embed.fs"

/* --- helpers ------------------------------------------------------------------ */

/* The Lua function that called the embed function (its chunkname is
 * "@dir/file.lua"). */
static void caller(lua_State *L, const char *function, lua_Debug *ar) {
    if (!lua_getstack(L, 1, ar) || !lua_getinfo(L, "S", ar) || ar->source[0] != '@')
        luaL_error(L, "embed.%s: the caller has no file (it was not loaded from a file)", function);
}

/* Directory of the caller's file on disk. Chunknames are relative to the
 * root that luna run / luna test store in the registry (an absolute
 * chunkname, or no root, is taken as it is). */
static const char *caller_dir(lua_State *L, const char *function) {
    lua_Debug ar;
    caller(L, function, &ar);
    const char *file = ar.source + 1;
    const char *slash = strrchr(file, '/');
    lua_getfield(L, LUA_REGISTRYINDEX, LUNA_ROOT_REGISTRY_KEY);
    const char *root = file[0] == '/' ? NULL : lua_tostring(L, -1);
    if (root && slash) {
        lua_pushlstring(L, file, (size_t)(slash - file));
        lua_pushfstring(L, "%s/%s", root, lua_tostring(L, -1));
        lua_remove(L, -2);
    } else if (root)
        lua_pushstring(L, root);
    else if (slash)
        lua_pushlstring(L, file, slash == file ? 1 : (size_t)(slash - file));
    else
        lua_pushliteral(L, ".");
    return lua_tostring(L, -1);
}

static char *join(const char *dir, const char *path) {
    size_t ld = strlen(dir), lp = strlen(path);
    char *full = malloc(ld + 1 + lp + 1);
    if (full) {
        memcpy(full, dir, ld);
        full[ld] = '/';
        memcpy(full + ld + 1, path, lp + 1);
    }
    return full;
}

#define BUILD_PREFIX "@build/"

/* The directory the patterns in arguments 1..n are relative to: what
 * build.lua generated for patterns of "@build/" (the registry has its
 * directory, set by luna.cmd.build.inject), else the caller's own. */
static const char *pattern_dir(lua_State *L, const char *function, int n) {
    int generated = 0;
    for (int i = 1; i <= n; ++i)
        if (strncmp(luaL_checkstring(L, i), BUILD_PREFIX, sizeof(BUILD_PREFIX) - 1) == 0)
            ++generated;
    if (generated == 0)
        return caller_dir(L, function);
    if (generated != n)
        luaL_error(L, "embed.%s: patterns of @build/ and of the sources cannot be mixed in one call", function);
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.build_files");
    if (!lua_isstring(L, -1))
        luaL_error(L, "embed.%s: @build/ needs a build script that generates files (build.lua)", function);
    return lua_tostring(L, -1);
}

/* Matches the patterns in arguments 1..n; raises on error. */
static void match_args(lua_State *L, const char *function, const char *dir, int n,
                       struct luna_embed_list *list) {
    const char **patterns = (const char **)lua_newuserdata(L, sizeof(char *) * (size_t)n);
    for (int i = 0; i < n; ++i) {
        patterns[i] = luaL_checkstring(L, i + 1);
        if (strncmp(patterns[i], BUILD_PREFIX, sizeof(BUILD_PREFIX) - 1) == 0)
            patterns[i] += sizeof(BUILD_PREFIX) - 1;
    }
    char err[512];
    if (luna_embed_match(dir, patterns, (size_t)n, list, err, sizeof(err)) != 0)
        luaL_error(L, "embed.%s: %s", function, err);
    lua_pop(L, 1);
}

/* A clean relative path: no leading '/', no empty, "." or ".." components.
 * "" (the root) only when allow_root. */
static int valid_path(const char *path, int allow_root) {
    if (*path == '\0')
        return allow_root;
    if (*path == '/')
        return 0;
    const char *start = path;
    for (const char *p = path;; ++p) {
        if (*p != '/' && *p != '\0')
            continue;
        size_t len = (size_t)(p - start);
        if (len == 0 || (len == 1 && start[0] == '.') || (len == 2 && start[0] == '.' && start[1] == '.'))
            return 0;
        if (*p == '\0')
            return 1;
        start = p + 1;
    }
}

static int fail(lua_State *L, const char *path, const char *code, const char *reason) {
    return luna_std_fail(L, "embed", code, "%s: %s", path, reason);
}

/* The path argument, or NULL with nil, error, "invalid" pushed (3 values). */
static const char *checked_path(lua_State *L, int allow_root) {
    const char *path = luaL_checkstring(L, 2);
    if (!valid_path(path, allow_root)) {
        luna_std_fail(L, "embed", "invalid", "invalid path \"%s\"", path);
        return NULL;
    }
    return path;
}

static int compare_entry(const void *key, const void *entry) {
    return strcmp((const char *)key, ((const Entry *)entry)->path);
}

static const Entry *find(const Fs *fs, const char *path) {
    return bsearch(path, fs->entries, fs->count, sizeof(Entry), compare_entry);
}

/* Is `path` a directory implied by the files ("" is the root)? */
static int is_dir(const Fs *fs, const char *path) {
    size_t len = strlen(path);
    if (len == 0)
        return fs->count > 0;
    for (size_t i = 0; i < fs->count; ++i) {
        const char *p = fs->entries[i].path;
        if (strncmp(p, path, len) == 0 && p[len] == '/')
            return 1;
    }
    return 0;
}

/* --- the file system object --------------------------------------------------- */

static Fs *check_fs(lua_State *L) {
    return (Fs *)luaL_checkudata(L, 1, FS_TYPE);
}

static int fs_gc(lua_State *L) {
    Fs *fs = check_fs(L);
    for (size_t i = 0; i < fs->count; ++i)
        free(fs->entries[i].path);
    free(fs->entries);
    free(fs->dir);
    fs->entries = NULL;
    fs->count = 0;
    fs->dir = NULL;
    return 0;
}

static int fs_tostring(lua_State *L) {
    lua_pushfstring(L, "embed.fs (%d files)", (int)check_fs(L)->count);
    return 1;
}

/* fs:read(path) -> string | nil, err, code */
static int fs_read(lua_State *L) {
    Fs *fs = check_fs(L);
    const char *path = checked_path(L, 0);
    if (!path)
        return 3;
    const Entry *entry = find(fs, path);
    if (!entry)
        return is_dir(fs, path) ? fail(L, path, "is_dir", "is a directory") : fail(L, path, "not_found", "no such file");
    if (entry->data || !fs->dir) {
        lua_pushlstring(L, entry->data ? (const char *)entry->data : "", entry->data ? entry->size : 0);
        return 1;
    }
    /* From disk (`luna run`): the read goes into the load trace. */
    char *full = join(fs->dir, entry->path);
    if (full)
        luna_runtime_trace(full);
    if (entry->size == 0) {
        free(full);
        lua_pushliteral(L, "");
        return 1;
    }
    FILE *file = full ? fopen(full, "rb") : NULL;
    free(full);
    if (!file)
        return luna_std_fail_errno(L, "embed", path, errno);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    size_t n;
    char chunk[LUAL_BUFFERSIZE];
    while ((n = fread(chunk, 1, sizeof(chunk), file)) > 0)
        luaL_addlstring(&b, chunk, n);
    int error = ferror(file);
    fclose(file);
    if (error)
        return fail(L, path, "io", "read error");
    luaL_pushresult(&b);
    return 1;
}

/* fs:exists(path) -> boolean */
static int fs_exists(lua_State *L) {
    Fs *fs = check_fs(L);
    const char *path = luaL_checkstring(L, 2);
    lua_pushboolean(L, valid_path(path, 0) && (find(fs, path) || is_dir(fs, path)));
    return 1;
}

/* fs:size(path) -> integer | nil, err, code */
static int fs_size(lua_State *L) {
    Fs *fs = check_fs(L);
    const char *path = checked_path(L, 0);
    if (!path)
        return 3;
    const Entry *entry = find(fs, path);
    if (!entry)
        return is_dir(fs, path) ? fail(L, path, "is_dir", "is a directory") : fail(L, path, "not_found", "no such file");
    lua_pushnumber(L, (lua_Number)entry->size);
    return 1;
}

typedef struct {
    const char *name; /* not terminated: name_len bytes */
    size_t name_len;
    const Entry *entry; /* a file child, or the first file under a directory child */
    int is_dir;
} Child;

static int compare_child(const void *a, const void *b) {
    const Child *x = a, *y = b;
    size_t n = x->name_len < y->name_len ? x->name_len : y->name_len;
    int c = memcmp(x->name, y->name, n);
    return c ? c : (x->name_len > y->name_len) - (x->name_len < y->name_len);
}

/* fs:list(dir?) -> {{name, path, is_dir, size?}, ...} | nil, err, code */
static int fs_list(lua_State *L) {
    Fs *fs = check_fs(L);
    size_t len;
    const char *arg = luaL_optlstring(L, 2, "", &len);
    /* A trailing '/' names the same directory. */
    lua_pushlstring(L, arg, len > 0 && arg[len - 1] == '/' ? len - 1 : len);
    const char *dir = lua_tostring(L, -1);
    if (!valid_path(dir, 1))
        return luna_std_fail(L, "embed", "invalid", "invalid path \"%s\"", arg);
    if (find(fs, dir))
        return fail(L, dir, "not_dir", "not a directory");
    if (!is_dir(fs, dir))
        return fail(L, dir, "not_found", "no such directory");
    size_t prefix = strlen(dir);
    if (prefix)
        ++prefix; /* the '/' */

    /* Files under a directory are contiguous in path order, so a repeated
     * child is always the previous one. */
    Child *children = (Child *)lua_newuserdata(L, sizeof(Child) * fs->count);
    size_t count = 0;
    for (size_t i = 0; i < fs->count; ++i) {
        const char *p = fs->entries[i].path;
        if (prefix && (strncmp(p, dir, prefix - 1) != 0 || p[prefix - 1] != '/'))
            continue;
        const char *rest = p + prefix;
        const char *slash = strchr(rest, '/');
        size_t name_len = slash ? (size_t)(slash - rest) : strlen(rest);
        if (count > 0 && children[count - 1].name_len == name_len &&
            memcmp(children[count - 1].name, rest, name_len) == 0)
            continue;
        children[count++] = (Child){rest, name_len, &fs->entries[i], slash != NULL};
    }
    /* By name: "b" goes before "b.txt", unlike the path order. */
    qsort(children, count, sizeof(Child), compare_child);

    lua_createtable(L, (int)count, 0);
    for (size_t i = 0; i < count; ++i) {
        const Child *c = &children[i];
        lua_createtable(L, 0, 4);
        lua_pushlstring(L, c->name, c->name_len);
        lua_setfield(L, -2, "name");
        lua_pushlstring(L, c->entry->path, prefix + c->name_len);
        lua_setfield(L, -2, "path");
        lua_pushboolean(L, c->is_dir);
        lua_setfield(L, -2, "is_dir");
        if (!c->is_dir) {
            lua_pushnumber(L, (lua_Number)c->entry->size);
            lua_setfield(L, -2, "size");
        }
        lua_rawseti(L, -2, (int)i + 1);
    }
    return 1;
}

/* fs:paths() -> {path, ...} */
static int fs_paths(lua_State *L) {
    Fs *fs = check_fs(L);
    lua_createtable(L, (int)fs->count, 0);
    for (size_t i = 0; i < fs->count; ++i) {
        lua_pushstring(L, fs->entries[i].path);
        lua_rawseti(L, -2, (int)i + 1);
    }
    return 1;
}

static Fs *new_fs(lua_State *L) {
    Fs *fs = (Fs *)lua_newuserdata(L, sizeof(Fs));
    fs->entries = NULL;
    fs->count = 0;
    fs->dir = NULL;
    luaL_getmetatable(L, FS_TYPE);
    lua_setmetatable(L, -2);
    return fs;
}

/* --- module functions ----------------------------------------------------------- */

/* In a binary (the runtime stored the embed table in the registry): the
 * declaration of this call, or a runtime error if the build did not see it.
 * Outside a binary: NULL. */
static const struct luna_bundle_embed *bundled(lua_State *L, const char *function, int n) {
    lua_getfield(L, LUA_REGISTRYINDEX, LUNA_EMBED_REGISTRY_KEY);
    const struct luna_bundle_embed *embeds = (const struct luna_bundle_embed *)lua_touserdata(L, -1);
    int in_binary = lua_islightuserdata(L, -1);
    lua_pop(L, 1);
    if (!in_binary)
        return NULL;
    lua_getfield(L, LUA_REGISTRYINDEX, LUNA_EMBED_REGISTRY_KEY ".count");
    size_t count = (size_t)lua_tointeger(L, -1);
    lua_pop(L, 1);

    lua_Debug ar;
    caller(L, function, &ar);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (int i = 1; i <= n; ++i) {
        if (i > 1)
            luaL_addchar(&b, '\n');
        luaL_addstring(&b, luaL_checkstring(L, i));
    }
    luaL_pushresult(&b);
    const char *patterns = lua_tostring(L, -1);
    for (size_t i = 0; i < count; ++i) {
        if (strcmp(embeds[i].chunkname, ar.source) == 0 && strcmp(embeds[i].patterns, patterns) == 0) {
            lua_pop(L, 1);
            return &embeds[i];
        }
    }
    luaL_error(L, "embed.%s(...) was not embedded by luna build: call it with literal strings "
                  "on the value of require(\"@std.embed\")", function);
    return NULL;
}

/* embed.files(pattern, ...) -> fs */
static int embed_files(lua_State *L) {
    int n = lua_gettop(L);
    if (n == 0)
        return luaL_error(L, "embed.files: at least one pattern is needed");
    const struct luna_bundle_embed *decl = bundled(L, "files", n);
    if (decl) {
        Fs *fs = new_fs(L);
        fs->entries = calloc(decl->count ? decl->count : 1, sizeof(Entry));
        if (!fs->entries)
            return luaL_error(L, "embed.files: out of memory");
        for (size_t i = 0; i < decl->count; ++i) {
            fs->entries[i].path = strdup(decl->files[i].path);
            if (!fs->entries[i].path)
                return luaL_error(L, "embed.files: out of memory");
            fs->entries[i].data = decl->files[i].data;
            fs->entries[i].size = decl->files[i].size;
            fs->count = i + 1;
        }
        return 1;
    }
    const char *dir = pattern_dir(L, "files", n);
    struct luna_embed_list list;
    match_args(L, "files", dir, n, &list);
    Fs *fs = new_fs(L);
    fs->dir = strdup(dir);
    fs->entries = calloc(list.count ? list.count : 1, sizeof(Entry));
    if (!fs->dir || !fs->entries) {
        luna_embed_list_free(&list);
        return luaL_error(L, "embed.files: out of memory");
    }
    for (size_t i = 0; i < list.count; ++i) {
        char *full = join(dir, list.paths[i]);
        struct stat info;
        fs->entries[i].size = full && stat(full, &info) == 0 ? (size_t)info.st_size : 0;
        free(full);
        fs->entries[i].path = list.paths[i]; /* owned by the fs now */
        fs->count = i + 1;
    }
    free(list.paths);
    return 1;
}

/* embed.file(path) -> string */
static int embed_file(lua_State *L) {
    if (lua_gettop(L) != 1)
        return luaL_error(L, "embed.file: exactly one path is needed");
    const char *pattern = luaL_checkstring(L, 1);
    const struct luna_bundle_embed *decl = bundled(L, "file", 1);
    if (decl) {
        /* The build checked that the pattern matches exactly one file. */
        lua_pushlstring(L, (const char *)decl->files[0].data, decl->files[0].size);
        return 1;
    }
    const char *dir = pattern_dir(L, "file", 1);
    struct luna_embed_list list;
    match_args(L, "file", dir, 1, &list);
    if (list.count != 1) {
        int count = (int)list.count;
        luna_embed_list_free(&list);
        return luaL_error(L, "embed.file: pattern \"%s\" matches %d files", pattern, count);
    }
    char *full = join(dir, list.paths[0]);
    luna_embed_list_free(&list);
    if (full)
        luna_runtime_trace(full);
    FILE *file = full ? fopen(full, "rb") : NULL;
    free(full);
    if (!file)
        return luaL_error(L, "embed.file: %s: %s", pattern, strerror(errno));
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    size_t got;
    char chunk[LUAL_BUFFERSIZE];
    while ((got = fread(chunk, 1, sizeof(chunk), file)) > 0)
        luaL_addlstring(&b, chunk, got);
    fclose(file);
    luaL_pushresult(&b);
    return 1;
}

int luaopen_std_embed(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"read", fs_read},
        {"exists", fs_exists},
        {"size", fs_size},
        {"list", fs_list},
        {"paths", fs_paths},
        {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"files", embed_files},
        {"file", embed_file},
        {NULL, NULL},
    };
    luaL_newmetatable(L, FS_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, fs_gc);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, fs_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_pop(L, 1);

    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
