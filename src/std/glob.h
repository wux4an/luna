/*
 *  ____________________________________
 * / luna/src/std/glob.h                \
 * |                                    |
 * | One glob matcher for @std.pattern, |
 * | fs.glob and @std.embed             |
 * |                                    |
 * | License: MPL 2.0                   |
 * |                                    |
 * \ Copyright (c) 2026 wux4an          /
 *  ------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_GLOB_H
#define LUNA_STD_GLOB_H

/* The glob matcher of @std.pattern, fs.glob and @std.embed
 * (internals/specs/std-pattern.md): one set of rules everywhere.
 *
 *   *        any characters except '/'
 *   ?        one character (one UTF-8 sequence) except '/'
 *   [abc] [a-z] [!a] [^a]   one character in (or not in) the set
 *   **       as a whole component: zero or more components
 *   {a,b}    any of the alternatives (nested; may contain '/')
 *   \x       x literally
 *
 * Header-only, like errors.h: every module that needs it gets its own
 * static copy (fs, embed and pattern link side by side in a binary).
 * Braces are expanded first (luna_glob_expand); the other rules work on
 * one component at a time (luna_glob_match_component) or on a whole path
 * (luna_glob_match_path). Matching is O(pattern × text) per component:
 * no exponential backtracking. */

#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#define LUNA_GLOB_PERIOD 1   /* a leading '.' of a name is matched only by a literal '.' */
#define LUNA_GLOB_CASEFOLD 2 /* ASCII letters match either case */
#define LUNA_GLOB_MAX_EXPANSIONS 1024

/* The length of the UTF-8 sequence at s (1 for an invalid byte) and its
 * code point in *cp. */
static inline size_t luna_glob_utf8(const char *s, size_t n, unsigned *cp) {
    const unsigned char *u = (const unsigned char *)s;
    unsigned c = u[0];
    size_t len = c >= 0xC2 && c <= 0xDF ? 2 : c >= 0xE0 && c <= 0xEF ? 3 : c >= 0xF0 && c <= 0xF4 ? 4 : 1;
    if (len > n)
        len = 1;
    for (size_t i = 1; i < len; ++i) {
        if ((u[i] & 0xC0) != 0x80) {
            len = 1;
            break;
        }
    }
    if (len == 1) {
        *cp = c;
    } else {
        unsigned v = c & (0xFF >> (len + 1));
        for (size_t i = 1; i < len; ++i)
            v = (v << 6) | (u[i] & 0x3F);
        *cp = v;
    }
    return len;
}

static inline unsigned luna_glob_fold(unsigned c, int flags) {
    if ((flags & LUNA_GLOB_CASEFOLD) && c >= 'A' && c <= 'Z')
        return c + ('a' - 'A');
    return c;
}

/* The end of the set starting at p ('['), or NULL when it does not
 * close. */
static inline const char *luna_glob_set_end(const char *p, const char *end) {
    const char *q = p + 1;
    if (q < end && (*q == '!' || *q == '^'))
        ++q;
    if (q < end && *q == ']')
        ++q; /* a leading ']' is a member */
    while (q < end && *q != ']') {
        if (*q == '\\' && q + 1 < end)
            ++q;
        ++q;
    }
    return q < end ? q + 1 : NULL;
}

/* Whether the set [p, after) contains c. */
static inline int luna_glob_set_has(const char *p, const char *after, unsigned c, int flags) {
    const char *q = p + 1, *close = after - 1;
    int negate = 0;
    if (*q == '!' || *q == '^')
        negate = 1, ++q;
    int found = 0;
    c = luna_glob_fold(c, flags);
    while (q < close) { /* a leading ']' is before `close`: a member */
        unsigned lo;
        if (*q == '\\' && q + 1 < close)
            ++q;
        q += luna_glob_utf8(q, (size_t)(after - q), &lo);
        unsigned hi = lo;
        if (q + 1 < close && *q == '-') {
            const char *r = q + 1;
            if (*r == '\\' && r + 1 < close)
                ++r;
            q = r + luna_glob_utf8(r, (size_t)(after - r), &hi);
        }
        lo = luna_glob_fold(lo, flags), hi = luna_glob_fold(hi, flags);
        if (c >= lo && c <= hi)
            found = 1;
    }
    return found != negate;
}

/* Whether the name [s, s+sn) matches the component pattern [p, p+pn)
 * (neither contains '/'). */
static inline int luna_glob_match_component(const char *p, size_t pn, const char *s, size_t sn, int flags) {
    if ((flags & LUNA_GLOB_PERIOD) && sn > 0 && s[0] == '.' && !(pn > 0 && p[0] == '.') &&
        !(pn > 1 && p[0] == '\\' && p[1] == '.'))
        return 0;
    size_t pi = 0, si = 0, star_p = (size_t)-1, star_s = 0;
    while (si < sn) {
        if (pi < pn) {
            char c = p[pi];
            if (c == '*') {
                star_p = pi++;
                star_s = si;
                continue;
            }
            unsigned cp;
            size_t len = luna_glob_utf8(s + si, sn - si, &cp);
            if (c == '?') {
                ++pi, si += len;
                continue;
            }
            if (c == '[') {
                const char *after = luna_glob_set_end(p + pi, p + pn);
                if (after) {
                    if (luna_glob_set_has(p + pi, after, cp, flags)) {
                        pi = (size_t)(after - p), si += len;
                        continue;
                    }
                    goto backtrack;
                }
                /* an unclosed '[' is literal (patterns are checked first) */
            }
            size_t step = 1;
            if (c == '\\' && pi + 1 < pn)
                c = p[pi + 1], step = 2;
            if (luna_glob_fold((unsigned char)c, flags) == luna_glob_fold((unsigned char)s[si], flags)) {
                pi += step, ++si;
                continue;
            }
        }
    backtrack:
        if (star_p != (size_t)-1) {
            unsigned cp;
            pi = star_p + 1;
            star_s += luna_glob_utf8(s + star_s, sn - star_s, &cp);
            si = star_s;
            continue;
        }
        return 0;
    }
    while (pi < pn && p[pi] == '*')
        ++pi;
    return pi == pn;
}

/* NULL if the pattern is well formed, else what is wrong with it. */
static inline const char *luna_glob_check(const char *pattern) {
    size_t n = strlen(pattern);
    int depth = 0;
    for (size_t i = 0; i < n; ++i) {
        char c = pattern[i];
        if (c == '\\') {
            if (i + 1 == n)
                return "a trailing \\";
            ++i;
        } else if (c == '[') {
            const char *after = luna_glob_set_end(pattern + i, pattern + n);
            if (!after)
                return "an unclosed [";
            for (const char *q = pattern + i; q < after; ++q)
                if (*q == '/')
                    return "a / inside [...]";
            i = (size_t)(after - pattern) - 1;
        } else if (c == '{') {
            ++depth;
        } else if (c == '}') {
            if (depth == 0)
                return "a } without {";
            --depth;
        } else if (c == '*' && i + 1 < n && pattern[i + 1] == '*') {
            int starts = i == 0 || pattern[i - 1] == '/' || pattern[i - 1] == '{' || pattern[i - 1] == ',';
            int ends = i + 2 == n || pattern[i + 2] == '/' || pattern[i + 2] == '}' || pattern[i + 2] == ',';
            if (!starts || !ends)
                return "** that is not a whole component";
            ++i;
        }
    }
    return depth ? "an unclosed {" : NULL;
}

/* Brace expansion: calls emit(text, length, data) for every alternative
 * of a checked pattern, in order. Returns 0, or -1 when there would be
 * more than LUNA_GLOB_MAX_EXPANSIONS, -2 when out of memory, or what
 * emit returned when it was not 0. */
typedef int (*luna_glob_emit)(const char *text, size_t length, void *data);

static inline int luna_glob_expand_into(const char *s, size_t n, luna_glob_emit emit, void *data, int *budget) {
    /* the first top-level '{' and its matching '}' */
    size_t open = (size_t)-1, close = 0;
    int depth = 0;
    for (size_t i = 0; i < n; ++i) {
        char c = s[i];
        if (c == '\\') {
            ++i;
        } else if (c == '[') {
            const char *after = luna_glob_set_end(s + i, s + n);
            if (after)
                i = (size_t)(after - s) - 1;
        } else if (c == '{') {
            if (depth++ == 0)
                open = i;
        } else if (c == '}' && depth > 0) {
            if (--depth == 0) {
                close = i;
                break;
            }
        }
    }
    if (open == (size_t)-1) {
        if (--*budget < 0)
            return -1;
        return emit(s, n, data);
    }
    size_t start = open + 1;
    depth = 0;
    for (size_t i = open + 1; i <= close; ++i) {
        char c = s[i];
        if (c == '\\') {
            ++i;
            continue;
        }
        if (c == '[') {
            const char *after = luna_glob_set_end(s + i, s + n);
            if (after && (size_t)(after - s) <= close) {
                i = (size_t)(after - s) - 1;
                continue;
            }
        }
        if (c == '{')
            ++depth;
        else if (c == '}' && depth > 0 && i != close)
            --depth;
        if ((c == ',' && depth == 0) || i == close) {
            size_t alt = i - start, rest = n - close - 1;
            char *buffer = (char *)malloc(open + alt + rest + 1);
            if (!buffer)
                return -2;
            memcpy(buffer, s, open);
            memcpy(buffer + open, s + start, alt);
            memcpy(buffer + open + alt, s + close + 1, rest);
            buffer[open + alt + rest] = '\0';
            int status = luna_glob_expand_into(buffer, open + alt + rest, emit, data, budget);
            free(buffer);
            if (status != 0)
                return status;
            start = i + 1;
        }
    }
    return 0;
}

static inline int luna_glob_expand(const char *pattern, luna_glob_emit emit, void *data) {
    int budget = LUNA_GLOB_MAX_EXPANSIONS;
    return luna_glob_expand_into(pattern, strlen(pattern), emit, data, &budget);
}

/* --- whole paths (no braces: expand first) --------------------------------- */

struct luna_glob_parts {
    const char **start;
    size_t *length;
    size_t count;
};

static inline int luna_glob_split(const char *s, struct luna_glob_parts *out) {
    size_t n = strlen(s), count = 1;
    for (size_t i = 0; i < n; ++i)
        if (s[i] == '/')
            ++count;
    out->start = (const char **)malloc(count * sizeof(char *));
    out->length = (size_t *)malloc(count * sizeof(size_t));
    if (!out->start || !out->length) {
        free(out->start);
        free(out->length);
        return 0;
    }
    out->count = 0;
    const char *part = s;
    for (size_t i = 0; i <= n; ++i) {
        if (i == n || s[i] == '/') {
            out->start[out->count] = part;
            out->length[out->count++] = (size_t)(s + i - part);
            part = s + i + 1;
        }
    }
    return 1;
}

struct luna_glob_path {
    struct luna_glob_parts p, s;
    unsigned char *memo; /* 0 unknown, 1 no, 2 yes */
    int flags;
};

static inline int luna_glob_path_from(struct luna_glob_path *m, size_t i, size_t j) {
    unsigned char *cell = &m->memo[i * (m->s.count + 1) + j];
    if (*cell)
        return *cell == 2;
    int result;
    if (i == m->p.count) {
        result = j == m->s.count;
    } else if (m->p.length[i] == 2 && m->p.start[i][0] == '*' && m->p.start[i][1] == '*') {
        int visible = j < m->s.count &&
                      !((m->flags & LUNA_GLOB_PERIOD) && m->s.length[j] > 0 && m->s.start[j][0] == '.');
        result = luna_glob_path_from(m, i + 1, j) || (visible && luna_glob_path_from(m, i, j + 1));
    } else {
        result = j < m->s.count &&
                 luna_glob_match_component(m->p.start[i], m->p.length[i], m->s.start[j], m->s.length[j], m->flags) &&
                 luna_glob_path_from(m, i + 1, j + 1);
    }
    *cell = result ? 2 : 1;
    return result;
}

/* Whether `path` matches a pattern without braces: 1, 0, or -1 when out
 * of memory. */
static inline int luna_glob_match_path(const char *pattern, const char *path, int flags) {
    struct luna_glob_path m = {{0}, {0}, NULL, flags};
    int result = -1;
    if (luna_glob_split(pattern, &m.p) && luna_glob_split(path, &m.s)) {
        m.memo = (unsigned char *)calloc((m.p.count + 1) * (m.s.count + 1), 1);
        if (m.memo)
            result = luna_glob_path_from(&m, 0, 0);
    }
    free(m.memo);
    free(m.p.start);
    free(m.p.length);
    free(m.s.start);
    free(m.s.length);
    return result;
}

#endif
