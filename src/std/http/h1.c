/*
 *  ______________________________________
 * / luna/src/std/http/h1.c               \
 * |                                      |
 * | @std.http core: HTTP/1.x over llhttp |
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

#include "std/std.h"

#include "lauxlib.h"
#include "llhttp.h"

#include <stdlib.h>
#include <string.h>

/* @std.http.native.h1: HTTP/1.x on the wire over llhttp
 * (internals/specs/std-http.md, "HTTP/1.x on the wire").
 *
 * A parser is fed what a connection read, a piece at a time:
 *
 *   parser:feed(data, from) -> next, event, value, body
 *
 * where `next` is the first byte of `data` not consumed and `event` is
 *   "head"     a message's head is complete: `value` is its table
 *              ({method, target | status, reason, version, headers =
 *              {name, value, ...}, keep_alive, chunked, content_length,
 *              upgrade, complete}); `complete` when the message has no
 *              body (the parser was told to skip it, or 1xx/204/304)
 *   "end"      the message ended: `value` its trailers ({name, value, ...})
 *              and keep_alive as the 5th result
 *   "upgrade"  the head of a CONNECT or Upgrade message ended: what follows
 *              `next` is not HTTP
 *   "more"     everything was consumed: feed more
 * and `body` lists the pieces of body found before the event (or nil). A
 * failure is nil, message, code ("invalid", "too_long"), kind ("url",
 * "headers", "body").
 *
 * llhttp runs in its strict mode (no lenient flags): a request with both
 * Content-Length and Transfer-Encoding, two Content-Lengths, a
 * Transfer-Encoding that does not end in chunked, obsolete line folding or
 * a bare LF is refused. Limits are checked before anything is kept. */

#define PARSER_META "luna.http.h1"

typedef struct {
    size_t name, name_len, value, value_len;
} H1Field;

typedef struct {
    llhttp_t p;
    lua_State *L; /* during feed */
    int body;     /* the stack index of the body list during feed, or 0 */
    int paused;   /* the event that paused llhttp: "head", "end" */
    int skip;     /* the next message has no body (a response to HEAD) */
    int no_body;  /* this message had none (skip, or 1xx/204/304) */
    /* The head (start line, headers, trailers) in one buffer. */
    char *buf;
    size_t len, cap;
    size_t url, url_len, reason, reason_len;
    int in_url, in_reason, in_name, in_value;
    H1Field *fields;
    int count, fields_cap, trailers_from;
    size_t max_head, max_url;
    int max_fields;
    const char *fail_kind;
} H1;

static int h1_append(H1 *h, const char *at, size_t length, const char *kind) {
    if (h->len + length > h->max_head) {
        h->fail_kind = kind;
        llhttp_set_error_reason(&h->p, kind[0] == 'u' ? "the request target is too long" : "the head is too long");
        return HPE_USER;
    }
    if (h->len + length > h->cap) {
        size_t cap = h->cap ? h->cap : 1024;
        while (cap < h->len + length)
            cap *= 2;
        char *buf = realloc(h->buf, cap);
        if (!buf) {
            h->fail_kind = "memory";
            llhttp_set_error_reason(&h->p, "out of memory");
            return HPE_USER;
        }
        h->buf = buf;
        h->cap = cap;
    }
    memcpy(h->buf + h->len, at, length);
    h->len += length;
    return 0;
}

static int h1_on_message_begin(llhttp_t *p) {
    H1 *h = p->data;
    h->len = h->url_len = h->reason_len = 0;
    h->in_url = h->in_reason = h->in_name = h->in_value = 0;
    h->count = h->trailers_from = 0;
    h->no_body = 0;
    return 0;
}

static int h1_on_url(llhttp_t *p, const char *at, size_t length) {
    H1 *h = p->data;
    if (!h->in_url) {
        h->in_url = 1;
        h->url = h->len;
    }
    h->url_len += length;
    if (h->url_len > h->max_url) {
        h->fail_kind = "url";
        llhttp_set_error_reason(p, "the request target is too long");
        return HPE_USER;
    }
    return h1_append(h, at, length, "url");
}

static int h1_on_status(llhttp_t *p, const char *at, size_t length) {
    H1 *h = p->data;
    if (!h->in_reason) {
        h->in_reason = 1;
        h->reason = h->len;
    }
    h->reason_len += length;
    return h1_append(h, at, length, "headers");
}

static int h1_on_header_field(llhttp_t *p, const char *at, size_t length) {
    H1 *h = p->data;
    if (!h->in_name) {
        if (h->count >= h->max_fields) {
            h->fail_kind = "headers";
            llhttp_set_error_reason(p, "too many header fields");
            return HPE_USER;
        }
        if (h->count == h->fields_cap) {
            int cap = h->fields_cap ? h->fields_cap * 2 : 32;
            H1Field *fields = realloc(h->fields, (size_t)cap * sizeof *fields);
            if (!fields) {
                h->fail_kind = "memory";
                llhttp_set_error_reason(p, "out of memory");
                return HPE_USER;
            }
            h->fields = fields;
            h->fields_cap = cap;
        }
        h->in_name = 1;
        h->in_value = 0;
        h->fields[h->count] = (H1Field){h->len, 0, h->len, 0};
    }
    h->fields[h->count].name_len += length;
    return h1_append(h, at, length, "headers");
}

static int h1_on_header_value(llhttp_t *p, const char *at, size_t length) {
    H1 *h = p->data;
    if (!h->in_value) {
        h->in_value = 1;
        h->fields[h->count].value = h->len;
    }
    h->fields[h->count].value_len += length;
    return h1_append(h, at, length, "headers");
}

static int h1_on_header_value_complete(llhttp_t *p) {
    H1 *h = p->data;
    if (h->in_name) {
        h->in_name = h->in_value = 0;
        h->count++;
    }
    return 0;
}

/* A message without a body is reported once, when it is complete: one
 * event (and one call) per bodiless request, the common case. */
static int h1_bodiless(const llhttp_t *p) {
    int chunked = (p->flags & F_CHUNKED) != 0;
    int length = (p->flags & F_CONTENT_LENGTH) != 0;
    if (p->type == HTTP_REQUEST)
        return !chunked && (!length || p->content_length == 0);
    int status = p->status_code;
    return status / 100 == 1 || status == 204 || status == 304 || (!chunked && length && p->content_length == 0);
}

static int h1_on_headers_complete(llhttp_t *p) {
    H1 *h = p->data;
    h->paused = 1; /* "head" */
    h->trailers_from = h->count;
    if (h->skip) {
        /* A response to HEAD: no body follows whatever its head says. */
        h->skip = 0;
        h->no_body = 1;
        return 1;
    }
    if (h1_bodiless(p)) {
        h->no_body = 1;
        /* A response that cannot have a body (1xx, 204, 304) has none,
         * whatever its head says: llhttp would read one for 104-199
         * (review: such a body escaped every limit). */
        if (p->type == HTTP_RESPONSE)
            return p->upgrade ? 2 : 1; /* 2: llhttp stops (HPE_PAUSED_UPGRADE) */
        return 0;
    }
    return HPE_PAUSED;
}

static int h1_on_body(llhttp_t *p, const char *at, size_t length) {
    H1 *h = p->data;
    lua_State *L = h->L;
    if (!h->body) {
        lua_newtable(L);
        h->body = lua_gettop(L);
    }
    lua_pushlstring(L, at, length);
    lua_rawseti(L, h->body, (int)lua_objlen(L, h->body) + 1);
    return 0;
}

static int h1_on_message_complete(llhttp_t *p) {
    H1 *h = p->data;
    if (h->paused == 1 && h->no_body) {
        /* An upgrade goes on to HPE_PAUSED_UPGRADE: one "upgrade" event. */
        if (p->upgrade)
            return 0;
        return HPE_PAUSED; /* still "head", with complete = true */
    }
    h->paused = 2; /* "end" */
    return HPE_PAUSED;
}

static const llhttp_settings_t h1_settings = {
    .on_message_begin = h1_on_message_begin,
    .on_url = h1_on_url,
    .on_status = h1_on_status,
    .on_header_field = h1_on_header_field,
    .on_header_value = h1_on_header_value,
    .on_header_value_complete = h1_on_header_value_complete,
    .on_headers_complete = h1_on_headers_complete,
    .on_body = h1_on_body,
    .on_message_complete = h1_on_message_complete,
};

/* The fields as a headers value's lists: {_names, _lower, _values, _n}
 * (src/std/http/internal/headers.lua sets its metatable). */
static void h1_push_fields(lua_State *L, H1 *h, int from, int to) {
    int n = to - from;
    char lower[256];
    lua_createtable(L, 0, 4);
    lua_createtable(L, n, 0);
    lua_createtable(L, n, 0);
    lua_createtable(L, n, 0);
    for (int i = from; i < to; ++i) {
        const char *name = h->buf + h->fields[i].name;
        size_t len = h->fields[i].name_len;
        lua_pushlstring(L, name, len);
        lua_rawseti(L, -4, i - from + 1);
        if (len <= sizeof lower) {
            for (size_t k = 0; k < len; ++k)
                lower[k] = (char)(name[k] >= 'A' && name[k] <= 'Z' ? name[k] + 32 : name[k]);
            lua_pushlstring(L, lower, len);
        } else {
            luaL_Buffer b;
            luaL_buffinit(L, &b);
            for (size_t k = 0; k < len; ++k)
                luaL_addchar(&b, (char)(name[k] >= 'A' && name[k] <= 'Z' ? name[k] + 32 : name[k]));
            luaL_pushresult(&b);
        }
        lua_rawseti(L, -3, i - from + 1);
        lua_pushlstring(L, h->buf + h->fields[i].value, h->fields[i].value_len);
        lua_rawseti(L, -2, i - from + 1);
    }
    lua_setfield(L, -4, "_values");
    lua_setfield(L, -3, "_lower");
    lua_setfield(L, -2, "_names");
    lua_pushinteger(L, n);
    lua_setfield(L, -2, "_n");
}

static void h1_push_head(lua_State *L, H1 *h, int complete) {
    llhttp_t *p = &h->p;
    lua_createtable(L, 0, 10);
    if (p->type == HTTP_REQUEST) {
        lua_pushstring(L, llhttp_method_name((llhttp_method_t)p->method));
        lua_setfield(L, -2, "method");
        lua_pushlstring(L, h->buf + h->url, h->url_len);
        lua_setfield(L, -2, "target");
    } else {
        lua_pushinteger(L, p->status_code);
        lua_setfield(L, -2, "status");
        lua_pushlstring(L, h->reason_len ? h->buf + h->reason : "", h->reason_len);
        lua_setfield(L, -2, "reason");
    }
    lua_pushfstring(L, "%d.%d", p->http_major, p->http_minor);
    lua_setfield(L, -2, "version");
    h1_push_fields(L, h, 0, h->trailers_from);
    lua_setfield(L, -2, "headers");
    lua_pushboolean(L, llhttp_should_keep_alive(p));
    lua_setfield(L, -2, "keep_alive");
    lua_pushboolean(L, (p->flags & F_CHUNKED) != 0);
    lua_setfield(L, -2, "chunked");
    if (p->flags & F_CONTENT_LENGTH) {
        lua_pushnumber(L, (lua_Number)p->content_length);
        lua_setfield(L, -2, "content_length");
    }
    lua_pushboolean(L, p->upgrade);
    lua_setfield(L, -2, "upgrade");
    lua_pushboolean(L, complete);
    lua_setfield(L, -2, "complete");
}

static H1 *h1_check(lua_State *L) {
    return luaL_checkudata(L, 1, PARSER_META);
}

/* The failure of llhttp: nil, message, code, kind. */
static int h1_failure(lua_State *L, H1 *h, llhttp_errno_t err) {
    const char *reason = llhttp_get_error_reason(&h->p);
    const char *kind = h->fail_kind ? h->fail_kind : "invalid";
    lua_pushnil(L);
    lua_pushfstring(L, "http: %s (%s)", reason ? reason : "malformed message", llhttp_errno_name(err));
    if (strcmp(kind, "url") == 0 || strcmp(kind, "headers") == 0) {
        lua_pushliteral(L, "too_long");
        lua_pushstring(L, kind);
    } else if (strcmp(kind, "memory") == 0) {
        lua_pushliteral(L, "memory");
        lua_pushliteral(L, "memory");
    } else {
        lua_pushliteral(L, "invalid");
        lua_pushliteral(L, "invalid");
    }
    return 4;
}

/* parser:feed(data, from) -> next, event, value, body, keep_alive */
static int h1_feed(lua_State *L) {
    H1 *h = h1_check(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    lua_Integer from = luaL_optinteger(L, 3, 1);
    luaL_argcheck(L, from >= 1 && (size_t)(from - 1) <= size, 3, "out of range");
    lua_settop(L, 3);
    llhttp_errno_t before = llhttp_get_errno(&h->p);
    if (before == HPE_PAUSED_UPGRADE) {
        /* After an upgrade the bytes are not HTTP: nothing is parsed (and
         * error_pos still points into an old buffer). */
        lua_pushnil(L);
        lua_pushliteral(L, "http: the connection was upgraded");
        lua_pushliteral(L, "invalid");
        lua_pushliteral(L, "invalid");
        return 4;
    }
    if (before == HPE_PAUSED)
        llhttp_resume(&h->p);
    h->L = L;
    h->body = 0;
    h->paused = 0;
    const char *start = data + from - 1;
    llhttp_errno_t err = llhttp_execute(&h->p, start, size - (size_t)(from - 1));
    h->L = NULL;
    lua_Integer next = (lua_Integer)size + 1;
    if (err == HPE_PAUSED || err == HPE_PAUSED_UPGRADE)
        next = from + (lua_Integer)(llhttp_get_error_pos(&h->p) - start);
    int body = h->body;
    if (err == HPE_PAUSED_UPGRADE) {
        lua_pushinteger(L, next);
        lua_pushliteral(L, "upgrade");
        h1_push_head(L, h, 1);
        return 3;
    }
    if (err == HPE_PAUSED && h->paused == 1) {
        lua_pushinteger(L, next);
        lua_pushliteral(L, "head");
        h1_push_head(L, h, h->no_body);
        if (h->no_body) {
            /* The message ended with its head: resume past message_complete. */
            lua_pushnil(L);
            lua_pushboolean(L, llhttp_should_keep_alive(&h->p));
            return 5;
        }
        return 3;
    }
    if (err == HPE_PAUSED && h->paused == 2) {
        lua_pushinteger(L, next);
        lua_pushliteral(L, "end");
        h1_push_fields(L, h, h->trailers_from, h->count);
        if (body)
            lua_pushvalue(L, body);
        else
            lua_pushnil(L);
        lua_pushboolean(L, llhttp_should_keep_alive(&h->p));
        return 5;
    }
    if (err != HPE_OK)
        return h1_failure(L, h, err);
    lua_pushinteger(L, next);
    lua_pushliteral(L, "more");
    lua_pushnil(L);
    if (body)
        lua_pushvalue(L, body);
    else
        lua_pushnil(L);
    return 4;
}

/* parser:finish() -> "end", trailers, nil, keep_alive (a body that ends at
 * the connection's end) | nil (nothing pending) | nil, message, code */
static int h1_finish(lua_State *L) {
    H1 *h = h1_check(L);
    if (llhttp_get_errno(&h->p) == HPE_PAUSED)
        llhttp_resume(&h->p);
    h->L = L;
    h->body = 0;
    h->paused = 0;
    lua_settop(L, 1);
    int needs_eof = llhttp_message_needs_eof(&h->p);
    llhttp_errno_t err = llhttp_finish(&h->p);
    h->L = NULL;
    if (err == HPE_PAUSED && h->paused == 2 && needs_eof) {
        lua_pushliteral(L, "end");
        h1_push_fields(L, h, h->trailers_from, h->count);
        lua_pushnil(L);
        lua_pushboolean(L, 0);
        return 4;
    }
    if (err == HPE_OK || err == HPE_PAUSED)
        return 0;
    return h1_failure(L, h, err);
}

/* parser:skip_body() -- the next message has no body (a response to HEAD). */
static int h1_skip_body(lua_State *L) {
    h1_check(L)->skip = 1;
    return 0;
}

/* parser:resume_after_upgrade() -- llhttp parses again (a refused upgrade). */
static int h1_resume(lua_State *L) {
    H1 *h = h1_check(L);
    if (llhttp_get_errno(&h->p) == HPE_PAUSED_UPGRADE)
        llhttp_resume_after_upgrade(&h->p);
    return 0;
}

static int h1_gc(lua_State *L) {
    H1 *h = luaL_checkudata(L, 1, PARSER_META);
    free(h->buf);
    free(h->fields);
    h->buf = NULL;
    h->fields = NULL;
    return 0;
}

/* parser("request" | "response", {head_bytes, url_bytes, fields}) */
static int h1_new(lua_State *L) {
    static const char *const kinds[] = {"request", "response", NULL};
    int kind = luaL_checkoption(L, 1, NULL, kinds);
    luaL_checktype(L, 2, LUA_TTABLE);
    lua_getfield(L, 2, "head_bytes");
    lua_getfield(L, 2, "url_bytes");
    lua_getfield(L, 2, "fields");
    lua_Integer head = luaL_checkinteger(L, -3), url = luaL_optinteger(L, -2, (lua_Integer)head),
                fields = luaL_checkinteger(L, -1);
    luaL_argcheck(L, head > 0 && url > 0 && fields > 0 && fields < 1 << 20, 2, "positive limits expected");
    lua_pop(L, 3);
    H1 *h = lua_newuserdata(L, sizeof *h);
    memset(h, 0, sizeof *h);
    h->max_head = (size_t)head;
    h->max_url = (size_t)url;
    h->max_fields = (int)fields;
    if (luaL_newmetatable(L, PARSER_META)) {
        static const luaL_Reg methods[] = {{"feed", h1_feed},
                                           {"finish", h1_finish},
                                           {"skip_body", h1_skip_body},
                                           {"resume_after_upgrade", h1_resume},
                                           {NULL, NULL}};
        lua_pushcfunction(L, h1_gc);
        lua_setfield(L, -2, "__gc");
        lua_newtable(L);
        luaL_register(L, NULL, methods);
        lua_setfield(L, -2, "__index");
    }
    lua_setmetatable(L, -2);
    llhttp_init(&h->p, kind == 0 ? HTTP_REQUEST : HTTP_RESPONSE, &h1_settings);
    h->p.data = h;
    return 1;
}

static int h1_library_version(lua_State *L) {
    lua_pushfstring(L, "%d.%d.%d", LLHTTP_VERSION_MAJOR, LLHTTP_VERSION_MINOR, LLHTTP_VERSION_PATCH);
    return 1;
}

int luaopen_std_http_native_h1(lua_State *L) {
    static const luaL_Reg functions[] = {{"parser", h1_new}, {"version", h1_library_version}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
