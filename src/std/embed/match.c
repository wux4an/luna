/*
 *  ________________________________________
 * / luna/src/std/embed/match.c             \
 * |                                        |
 * | @std.embed: pattern matching shared by |
 * | build and run                          |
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

#include "match.h"
#include "std/glob.h"

#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifdef _WIN32
/* (mingw-w64's C library has no strndup) */
static char *luna_strndup(const char *text, size_t length) {
    char *copy = malloc(length + 1);
    if (copy) {
        memcpy(copy, text, length);
        copy[length] = '\0';
    }
    return copy;
}
#define strndup luna_strndup
#endif

/* Growable list of paths; errors are reported through `failed`. */
struct matcher {
    struct luna_embed_list *out;
    size_t capacity;
    size_t matched; /* matches of the current pattern */
    char *err;
    size_t err_size;
    int failed;
};

static void fail(struct matcher *m, const char *format, const char *value) {
    if (!m->failed)
        snprintf(m->err, m->err_size, format, value);
    m->failed = 1;
}

static char *join(const char *a, const char *b) {
    size_t la = strlen(a), lb = strlen(b);
    char *path = malloc(la + 1 + lb + 1);
    if (!path)
        return NULL;
    memcpy(path, a, la);
    path[la] = '/';
    memcpy(path + la + 1, b, lb + 1);
    return path;
}

static void add(struct matcher *m, const char *rel) {
    struct luna_embed_list *out = m->out;
    if (out->count == m->capacity) {
        size_t capacity = m->capacity ? m->capacity * 2 : 16;
        char **paths = realloc(out->paths, capacity * sizeof(char *));
        if (!paths) {
            fail(m, "%s", "out of memory");
            return;
        }
        out->paths = paths;
        m->capacity = capacity;
    }
    char *copy = strdup(rel);
    if (!copy) {
        fail(m, "%s", "out of memory");
        return;
    }
    out->paths[out->count++] = copy;
    m->matched++;
}

/* Entry names of a directory, sorted (deterministic output and errors). */
static char **list_dir(const char *path, size_t *count) {
    *count = 0;
    DIR *dir = opendir(path);
    if (!dir)
        return NULL;
    size_t capacity = 16;
    char **names = malloc(capacity * sizeof(char *));
    struct dirent *entry;
    while (names && (entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            continue;
        if (*count == capacity) {
            char **grown = realloc(names, (capacity *= 2) * sizeof(char *));
            if (!grown) {
                break;
            }
            names = grown;
        }
        names[(*count)++] = strdup(entry->d_name);
    }
    closedir(dir);
    return names;
}

static int compare_names(const void *a, const void *b) {
    return strcmp(*(char *const *)a, *(char *const *)b);
}

static void free_names(char **names, size_t count) {
    for (size_t i = 0; i < count; ++i)
        free(names[i]);
    free(names);
}

/* 1 = regular file, 2 = directory, 0 = anything else (stat follows links). */
static int kind(const char *path) {
    struct stat info;
    if (stat(path, &info) != 0)
        return 0;
    return S_ISREG(info.st_mode) ? 1 : S_ISDIR(info.st_mode) ? 2 : 0;
}

/* `rel` joined with a name ("" is the base itself). */
static char *join_rel(const char *rel, const char *name) {
    return *rel ? join(rel, name) : strdup(name);
}

/* Adds every file under the directory `full` (`rel` relative to the base),
 * skipping hidden entries. */
static void add_tree(struct matcher *m, const char *full, const char *rel) {
    size_t count;
    char **names = list_dir(full, &count);
    if (!names)
        return;
    qsort(names, count, sizeof(char *), compare_names);
    for (size_t i = 0; i < count && !m->failed; ++i) {
        if (!names[i] || names[i][0] == '.')
            continue;
        char *child = join(full, names[i]);
        char *child_rel = join_rel(rel, names[i]);
        if (!child || !child_rel)
            fail(m, "%s", "out of memory");
        else if (kind(child) == 1)
            add(m, child_rel);
        else if (kind(child) == 2)
            add_tree(m, child, child_rel);
        else
            fail(m, "%s: not a regular file or directory", child_rel);
        free(child);
        free(child_rel);
    }
    free_names(names, count);
}

/* Matches components[index..] under `full` (`rel` relative to the base, ""
 * for the base itself). */
static void walk(struct matcher *m, char **components, size_t n, size_t index,
                 const char *full, const char *rel) {
    const char *component = components[index];
    if (strcmp(component, "**") == 0) {
        /* Zero directories here; then one more for each visible subdirectory.
         * Last, it is everything below. */
        if (index + 1 == n) {
            add_tree(m, full, rel);
            return;
        }
        walk(m, components, n, index + 1, full, rel);
        size_t count;
        char **names = list_dir(full, &count);
        if (!names)
            return;
        qsort(names, count, sizeof(char *), compare_names);
        for (size_t i = 0; i < count && !m->failed; ++i) {
            if (!names[i] || names[i][0] == '.')
                continue;
            char *child = join(full, names[i]);
            char *child_rel = join_rel(rel, names[i]);
            if (!child || !child_rel)
                fail(m, "%s", "out of memory");
            else if (kind(child) == 2)
                walk(m, components, n, index, child, child_rel);
            free(child);
            free(child_rel);
        }
        free_names(names, count);
        return;
    }
    size_t count;
    char **names = list_dir(full, &count);
    if (!names)
        return;
    qsort(names, count, sizeof(char *), compare_names);
    size_t length = strlen(component);
    for (size_t i = 0; i < count && !m->failed; ++i) {
        if (!names[i] || !luna_glob_match_component(component, length, names[i], strlen(names[i]), LUNA_GLOB_PERIOD))
            continue;
        char *child = join(full, names[i]);
        char *child_rel = join_rel(rel, names[i]);
        if (!child || !child_rel) {
            fail(m, "%s", "out of memory");
        } else {
            int k = kind(child);
            if (index + 1 < n) {
                if (k == 2)
                    walk(m, components, n, index + 1, child, child_rel);
            } else if (k == 1) {
                add(m, child_rel);
            } else if (k == 2) {
                add_tree(m, child, child_rel);
            } else {
                fail(m, "%s: not a regular file or directory", child_rel);
            }
        }
        free(child);
        free(child_rel);
    }
    free_names(names, count);
}

/* Splits a pattern into its components; NULL if it is not a clean relative
 * path (empty, absolute, trailing '/', empty, "." or ".." components). */
static char **split(const char *pattern, char **copy, size_t *n) {
    *n = 0;
    *copy = NULL;
    size_t len = strlen(pattern);
    if (len == 0 || pattern[0] == '/' || pattern[len - 1] == '/')
        return NULL;
    *copy = strdup(pattern);
    char **components = calloc(len + 1, sizeof(char *));
    if (!*copy || !components) {
        free(components);
        return NULL;
    }
    char *start = *copy;
    for (char *p = *copy;; ++p) {
        if (*p != '/' && *p != '\0')
            continue;
        int end = *p == '\0';
        *p = '\0';
        if (*start == '\0' || strcmp(start, ".") == 0 || strcmp(start, "..") == 0) {
            free(components);
            return NULL;
        }
        components[(*n)++] = start;
        if (end)
            break;
        start = p + 1;
    }
    return components;
}

/* One alternative of a pattern (braces expanded): walked under the base. */
struct expansion {
    struct matcher *m;
    const char *dir;
    const char *pattern; /* as written, for messages */
};

static int walk_alternative(const char *text, size_t length, void *data) {
    struct expansion *e = (struct expansion *)data;
    struct matcher *m = e->m;
    char *alternative = strndup(text, length);
    if (!alternative) {
        fail(m, "%s", "out of memory");
        return 1;
    }
    char *copy;
    size_t n;
    char **components = split(alternative, &copy, &n);
    if (!components)
        fail(m, "invalid pattern \"%s\": it must be a relative path without . or .. components", e->pattern);
    else
        walk(m, components, n, 0, e->dir, "");
    free(components);
    free(copy);
    free(alternative);
    return m->failed;
}

int luna_embed_match(const char *dir, const char *const *patterns, size_t count,
                     struct luna_embed_list *out, char *err, size_t err_size) {
    out->paths = NULL;
    out->count = 0;
    struct matcher m = {out, 0, 0, err, err_size, 0};
    for (size_t i = 0; i < count && !m.failed; ++i) {
        const char *problem = luna_glob_check(patterns[i]);
        if (problem) {
            if (!m.failed)
                snprintf(err, err_size, "invalid pattern \"%s\": %s", patterns[i], problem);
            m.failed = 1;
            break;
        }
        m.matched = 0;
        struct expansion e = {&m, dir, patterns[i]};
        int status = luna_glob_expand(patterns[i], walk_alternative, &e);
        if (status == -1)
            fail(&m, "invalid pattern \"%s\": too many alternatives", patterns[i]);
        else if (status == -2)
            fail(&m, "%s", "out of memory");
        if (!m.failed && m.matched == 0)
            fail(&m, "pattern \"%s\": no matching files", patterns[i]);
    }
    if (m.failed) {
        luna_embed_list_free(out);
        return -1;
    }
    qsort(out->paths, out->count, sizeof(char *), compare_names);
    size_t unique = 0;
    for (size_t i = 0; i < out->count; ++i) {
        if (unique > 0 && strcmp(out->paths[unique - 1], out->paths[i]) == 0)
            free(out->paths[i]);
        else
            out->paths[unique++] = out->paths[i];
    }
    out->count = unique;
    return 0;
}

void luna_embed_list_free(struct luna_embed_list *list) {
    for (size_t i = 0; i < list->count; ++i)
        free(list->paths[i]);
    free(list->paths);
    list->paths = NULL;
    list->count = 0;
}
