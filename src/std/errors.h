/*
 *  ______________________________________
 * / luna/src/std/errors.h                \
 * |                                      |
 * | @std error convention: nil, message, |
 * | code                                 |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_ERRORS_H
#define LUNA_STD_ERRORS_H

/* The error convention of every @std module (internals/specs/std-conventions.md):
 * an expected failure returns nil, "<func>: <message>", <code>.
 *
 * Header-only on purpose: every native module that includes it gets its own
 * static copy, so a binary that links several modules has no duplicate
 * symbols, and one that links none carries nothing. */

#include "lauxlib.h"
#include "lua.h"

#include <ctype.h>
#include <errno.h>
#include <stdarg.h>
#include <string.h>

/* The stable code of an errno value ("io" for any other). */
static inline const char *luna_std_errno_code(int err) {
    switch (err) {
    case ENOENT:
    case ESRCH:
        return "not_found";
    case EEXIST:
        return "exists";
    case EACCES:
    case EPERM:
        return "permission";
    case EISDIR:
        return "is_dir";
    case ENOTDIR:
        return "not_dir";
    case ENOTEMPTY:
        return "not_empty";
    case EBUSY:
    case ETXTBSY:
        return "busy";
    case EXDEV:
        return "cross_device";
    case ENOSPC:
#ifdef EDQUOT
    case EDQUOT:
#endif
        return "no_space";
    case EROFS:
        return "read_only";
    case ELOOP:
        return "loop";
    case ENAMETOOLONG:
        return "name_too_long";
    case EINVAL:
        return "invalid";
    case ENOSYS:
        return "unsupported";
    case ETIMEDOUT:
        return "timeout";
    case ECONNREFUSED:
        return "refused";
    case ENETUNREACH:
    case EHOSTUNREACH:
    case ENETDOWN:
#ifdef EHOSTDOWN
    case EHOSTDOWN:
#endif
        return "unreachable";
    case ECONNRESET:
    case ECONNABORTED:
        return "reset";
    case EPIPE:
    case ENOTCONN:
        return "closed";
    case EADDRINUSE:
        return "address_in_use";
    case EADDRNOTAVAIL:
    case EAFNOSUPPORT:
        return "unavailable";
    case EMFILE:
    case ENFILE:
        return "limit";
    case ENOBUFS:
    case ENOMEM:
        return "memory";
    default:
        return "io";
    }
}

/* nil, "<func>: <message>", code. `message` is a format for
 * lua_pushfstring (%s %d %f %p %c %%). Returns 3. */
static inline int luna_std_fail(lua_State *L, const char *func, const char *code, const char *fmt, ...) {
    va_list args;
    lua_pushnil(L);
    lua_pushstring(L, func);
    lua_pushliteral(L, ": ");
    va_start(args, fmt);
    lua_pushvfstring(L, fmt, args);
    va_end(args);
    lua_concat(L, 3);
    lua_pushstring(L, code);
    return 3;
}

/* nil, "<func>: <subject>: <reason>", code of err, where reason is
 * strerror(err) with its first letter in lower case, as Go prints it.
 * Returns 3. */
static inline int luna_std_fail_errno(lua_State *L, const char *func, const char *subject, int err) {
    char reason[128];
    const char *text = strerror(err);
    size_t len = strlen(text);
    if (len >= sizeof(reason))
        len = sizeof(reason) - 1;
    memcpy(reason, text, len);
    reason[len] = '\0';
    if (len > 1 && isupper((unsigned char)reason[0]) && !isupper((unsigned char)reason[1]))
        reason[0] = (char)tolower((unsigned char)reason[0]);
    return luna_std_fail(L, func, luna_std_errno_code(err), "%s: %s", subject, reason);
}

#endif
