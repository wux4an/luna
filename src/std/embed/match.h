/*
 *  ________________________________________
 * / luna/src/std/embed/match.h             \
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

#ifndef LUNA_STD_EMBED_MATCH_H
#define LUNA_STD_EMBED_MATCH_H

#include <stddef.h>

/* Files matched by @std.embed patterns (internals/specs/std-embed.md), shared by
 * `luna build` (luna.internal.embed_match) and the module in `luna run`, so
 * both resolve a declaration the same way. */
struct luna_embed_list {
    char **paths; /* relative to the base directory, '/'-separated, sorted, unique */
    size_t count;
};

/* Matches `patterns` under `dir`. Each pattern is a relative path whose
 * components are fnmatch(3) patterns with FNM_PERIOD (a leading '.' must be
 * matched explicitly). A matched directory adds its whole tree, skipping
 * entries that start with '.'. Returns 0 and fills `out`, or -1 with a
 * message in `err`: an invalid pattern, a pattern without matches, or a
 * match that is neither a regular file nor a directory. */
int luna_embed_match(const char *dir, const char *const *patterns, size_t count,
                     struct luna_embed_list *out, char *err, size_t err_size);

void luna_embed_list_free(struct luna_embed_list *list);

#endif
