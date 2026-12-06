/*
 *  _____________________________________
 * / luna/src/std/http/h2.c              \
 * |                                     |
 * | @std.http core: HTTP/2 over nghttp2 |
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

#include "lauxlib.h"
#include "nghttp2/nghttp2.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* @std.http.native.h2: HTTP/2 over nghttp2 (internals/specs/std-http.md,
 * "HTTP/2"), in steps like h1.c: a session is fed what the connection
 * read and answers events; what it has to send is taken with pending().
 * Nothing here touches a socket or waits.
 *
 *   session:feed(data)        -> events | nil, message, code
 *   session:pending()         -> bytes to write, events
 *   session:submit_response(stream, status, {name, value, ...}, has_body)
 *   session:submit_request({name, value, ...}, body) -> stream
 *   session:send(stream, data, eof) -> bytes still buffered for the stream
 *   session:consume(stream, n), session:rst(stream, code), session:goaway(code)
 *
 * Events are tables: {"headers", stream, {name, value, ...}, end_stream},
 * {"data", stream, bytes}, {"end", stream}, {"close", stream, error_code},
 * {"goaway", last_stream, error_code}. A stream's body to send waits in a
 * buffer here until flow control lets nghttp2 take it. */

#define SESSION_META "luna.http.h2"

typedef struct H2Out {
    char *buf;
    size_t len, off, cap;
    int eof;
    struct H2Out *prev, *next; /* every buffer of the session, freed with it */
} H2Out;

typedef struct {
    nghttp2_session *s;
    lua_State *L;
    int events;          /* the events list's stack index during a call */
    int header_list;     /* the headers being received: a registry ref */
    size_t header_bytes; /* their size so far */
    int header_count;
    size_t max_header_bytes;
    int max_fields;
    H2Out *outs;
} H2;

static void h2_out_free(H2 *h, H2Out *out) {
    if (out->prev)
        out->prev->next = out->next;
    else
        h->outs = out->next;
    if (out->next)
        out->next->prev = out->prev;
    free(out->buf);
    free(out);
}

static void h2_event_begin(H2 *h, const char *kind, int32_t stream) {
    lua_State *L = h->L;
    lua_createtable(L, 4, 0);
    lua_pushstring(L, kind);
    lua_rawseti(L, -2, 1);
    lua_pushinteger(L, stream);
    lua_rawseti(L, -2, 2);
}

static void h2_event_end(H2 *h) {
    lua_State *L = h->L;
    lua_rawseti(L, h->events, (int)lua_objlen(L, h->events) + 1);
}

static int h2_on_begin_headers(nghttp2_session *s, const nghttp2_frame *frame, void *user) {
    (void)s;
    H2 *h = user;
    (void)frame;
    lua_State *L = h->L;
    if (h->header_list != LUA_NOREF)
        luaL_unref(L, LUA_REGISTRYINDEX, h->header_list);
    lua_newtable(L);
    h->header_list = luaL_ref(L, LUA_REGISTRYINDEX);
    h->header_bytes = 0;
    h->header_count = 0;
    return 0;
}

static int h2_on_header(nghttp2_session *s, const nghttp2_frame *frame, const uint8_t *name, size_t namelen,
                        const uint8_t *value, size_t valuelen, uint8_t flags, void *user) {
    (void)flags;
    H2 *h = user;
    h->header_bytes += namelen + valuelen + 32;
    h->header_count++;
    if (h->header_bytes > h->max_header_bytes || h->header_count > h->max_fields) {
        /* Too many or too large: the stream is reset (431 cannot be sent
         * before the headers are whole). */
        nghttp2_submit_rst_stream(s, NGHTTP2_FLAG_NONE, frame->hd.stream_id, NGHTTP2_REFUSED_STREAM);
        return NGHTTP2_ERR_TEMPORAL_CALLBACK_FAILURE;
    }
    lua_State *L = h->L;
    lua_rawgeti(L, LUA_REGISTRYINDEX, h->header_list);
    int n = (int)lua_objlen(L, -1);
    lua_pushlstring(L, (const char *)name, namelen);
    lua_rawseti(L, -2, n + 1);
    lua_pushlstring(L, (const char *)value, valuelen);
    lua_rawseti(L, -2, n + 2);
    lua_pop(L, 1);
    return 0;
}

static int h2_on_frame_recv(nghttp2_session *s, const nghttp2_frame *frame, void *user) {
    (void)s;
    H2 *h = user;
    lua_State *L = h->L;
    int32_t stream = frame->hd.stream_id;
    int end_stream = (frame->hd.flags & NGHTTP2_FLAG_END_STREAM) != 0;
    switch (frame->hd.type) {
    case NGHTTP2_HEADERS:
        h2_event_begin(h, "headers", stream);
        if (h->header_list != LUA_NOREF) {
            lua_rawgeti(L, LUA_REGISTRYINDEX, h->header_list);
            luaL_unref(L, LUA_REGISTRYINDEX, h->header_list);
            h->header_list = LUA_NOREF;
        } else {
            lua_newtable(L);
        }
        lua_rawseti(L, -2, 3);
        lua_pushboolean(L, end_stream);
        lua_rawseti(L, -2, 4);
        h2_event_end(h);
        if (end_stream) {
            h2_event_begin(h, "end", stream);
            h2_event_end(h);
        }
        break;
    case NGHTTP2_DATA:
        if (end_stream) {
            h2_event_begin(h, "end", stream);
            h2_event_end(h);
        }
        break;
    case NGHTTP2_GOAWAY:
        h2_event_begin(h, "goaway", frame->goaway.last_stream_id);
        lua_pushinteger(L, frame->goaway.error_code);
        lua_rawseti(L, -2, 3);
        h2_event_end(h);
        break;
    default:
        break;
    }
    return 0;
}

static int h2_on_data_chunk(nghttp2_session *s, uint8_t flags, int32_t stream, const uint8_t *data, size_t len,
                            void *user) {
    (void)s;
    (void)flags;
    H2 *h = user;
    h2_event_begin(h, "data", stream);
    lua_pushlstring(h->L, (const char *)data, len);
    lua_rawseti(h->L, -2, 3);
    h2_event_end(h);
    return 0;
}

static int h2_on_stream_close(nghttp2_session *s, int32_t stream, uint32_t error_code, void *user) {
    H2 *h = user;
    H2Out *out = nghttp2_session_get_stream_user_data(s, stream);
    if (out) {
        nghttp2_session_set_stream_user_data(s, stream, NULL);
        h2_out_free(h, out);
    }
    if (!h->L)
        return 0; /* (the session is being freed) */
    h2_event_begin(h, "close", stream);
    lua_pushinteger(h->L, error_code);
    lua_rawseti(h->L, -2, 3);
    h2_event_end(h);
    return 0;
}

/* nghttp2 takes a stream's body from its buffer here. */
static nghttp2_ssize h2_read_body(nghttp2_session *s, int32_t stream, uint8_t *buf, size_t length, uint32_t *flags,
                                  nghttp2_data_source *source, void *user) {
    (void)source;
    (void)user;
    H2Out *out = nghttp2_session_get_stream_user_data(s, stream);
    if (!out) {
        *flags |= NGHTTP2_DATA_FLAG_EOF;
        return 0;
    }
    size_t have = out->len - out->off;
    if (have == 0) {
        if (out->eof) {
            *flags |= NGHTTP2_DATA_FLAG_EOF;
            return 0;
        }
        return NGHTTP2_ERR_DEFERRED;
    }
    size_t n = have < length ? have : length;
    memcpy(buf, out->buf + out->off, n);
    out->off += n;
    if (out->off == out->len) {
        out->off = out->len = 0;
        if (out->eof)
            *flags |= NGHTTP2_DATA_FLAG_EOF;
    }
    return (nghttp2_ssize)n;
}

static H2 *h2_check(lua_State *L) {
    H2 *h = luaL_checkudata(L, 1, SESSION_META);
    if (!h->s)
        luaL_error(L, "http: the HTTP/2 session is closed");
    return h;
}

/* Starts collecting events at the top of the stack. */
static void h2_begin(lua_State *L, H2 *h) {
    lua_newtable(L);
    h->events = lua_gettop(L);
    h->L = L;
}

static int h2_fail(lua_State *L, int rv) {
    lua_pushnil(L);
    lua_pushfstring(L, "http2: %s", nghttp2_strerror(rv));
    lua_pushstring(L, rv == NGHTTP2_ERR_FLOODED ? "limit" : "invalid");
    return 3;
}

/* session:feed(data) -> events | nil, message, code */
static int h2_feed(lua_State *L) {
    H2 *h = h2_check(L);
    size_t length;
    const char *data = luaL_checklstring(L, 2, &length);
    h2_begin(L, h);
    nghttp2_ssize rv = nghttp2_session_mem_recv2(h->s, (const uint8_t *)data, length);
    h->L = NULL;
    if (rv < 0)
        return h2_fail(L, (int)rv);
    return 1;
}

/* session:pending() -> bytes, events */
static int h2_pending(lua_State *L) {
    H2 *h = h2_check(L);
    h2_begin(L, h);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (;;) {
        const uint8_t *data;
        nghttp2_ssize n = nghttp2_session_mem_send2(h->s, &data);
        if (n < 0) {
            h->L = NULL;
            return h2_fail(L, (int)n);
        }
        if (n == 0)
            break;
        luaL_addlstring(&b, (const char *)data, (size_t)n);
    }
    luaL_pushresult(&b);
    h->L = NULL;
    lua_pushvalue(L, h->events);
    return 2;
}

/* The {name, value, ...} list at `index` as nghttp2_nv (Lua strings stay
 * alive on the stack while used). */
static nghttp2_nv *h2_nva(lua_State *L, int index, size_t *count) {
    luaL_checktype(L, index, LUA_TTABLE);
    int n = (int)lua_objlen(L, index) / 2;
    nghttp2_nv *nva = lua_newuserdata(L, sizeof(nghttp2_nv) * (size_t)(n > 0 ? n : 1));
    for (int i = 0; i < n; ++i) {
        size_t nl, vl;
        lua_rawgeti(L, index, 2 * i + 1);
        const char *name = luaL_checklstring(L, -1, &nl);
        lua_pop(L, 1);
        lua_rawgeti(L, index, 2 * i + 2);
        const char *value = luaL_checklstring(L, -1, &vl);
        lua_pop(L, 1);
        nva[i] = (nghttp2_nv){(uint8_t *)name, (uint8_t *)value, nl, vl, NGHTTP2_NV_FLAG_NONE};
    }
    *count = (size_t)n;
    return nva;
}

static int h2_attach_out(H2 *h, int32_t stream) {
    H2Out *out = calloc(1, sizeof *out);
    if (!out)
        return -1;
    out->next = h->outs;
    if (h->outs)
        h->outs->prev = out;
    h->outs = out;
    if (nghttp2_session_set_stream_user_data(h->s, stream, out) != 0) {
        /* the stream is gone (reset meanwhile): nothing will free it */
        h2_out_free(h, out);
        return 1;
    }
    return 0;
}

/* session:submit_response(stream, status, headers, has_body) */
static int h2_submit_response(lua_State *L) {
    H2 *h = h2_check(L);
    int32_t stream = (int32_t)luaL_checkinteger(L, 2);
    int status = (int)luaL_checkinteger(L, 3);
    int has_body = lua_toboolean(L, 5);
    size_t count;
    nghttp2_nv *given = h2_nva(L, 4, &count);
    nghttp2_nv *nva = lua_newuserdata(L, sizeof(nghttp2_nv) * (count + 1));
    char status_text[4];
    snprintf(status_text, sizeof status_text, "%03d", status % 1000);
    nva[0] = (nghttp2_nv){(uint8_t *)":status", (uint8_t *)status_text, 7, 3, NGHTTP2_NV_FLAG_NONE};
    memcpy(nva + 1, given, sizeof(nghttp2_nv) * count);
    nghttp2_data_provider2 provider = {.read_callback = h2_read_body};
    int attached = has_body ? h2_attach_out(h, stream) : 0;
    if (attached < 0)
        return luaL_error(L, "http2: out of memory");
    if (attached > 0) {
        lua_pushnil(L);
        lua_pushliteral(L, "http2: the stream was reset");
        lua_pushliteral(L, "reset");
        return 3;
    }
    int rv = nghttp2_submit_response2(h->s, stream, nva, count + 1, has_body ? &provider : NULL);
    if (rv != 0)
        return h2_fail(L, rv);
    lua_pushboolean(L, 1);
    return 1;
}

/* session:submit_request(headers, body) -> stream: `body` a string (all
 * of it), true (sent later with send, once pending() let the request
 * go out), or nil. */
static int h2_submit_request(lua_State *L) {
    H2 *h = h2_check(L);
    int has_body = lua_toboolean(L, 3);
    size_t body_length = 0;
    const char *body = lua_type(L, 3) == LUA_TSTRING ? lua_tolstring(L, 3, &body_length) : NULL;
    size_t count;
    nghttp2_nv *nva = h2_nva(L, 2, &count);
    nghttp2_data_provider2 provider = {.read_callback = h2_read_body};
    /* A client's stream exists once its HEADERS go out: its buffer is
     * given to nghttp2 with the request. */
    H2Out *out = NULL;
    if (has_body) {
        out = calloc(1, sizeof *out);
        if (!out)
            return luaL_error(L, "http2: out of memory");
        out->next = h->outs;
        if (h->outs)
            h->outs->prev = out;
        h->outs = out;
        if (body) {
            out->buf = malloc(body_length ? body_length : 1);
            if (!out->buf)
                return luaL_error(L, "http2: out of memory");
            memcpy(out->buf, body, body_length);
            out->len = out->cap = body_length;
            out->eof = 1;
        }
    }
    int32_t stream = nghttp2_submit_request2(h->s, NULL, nva, count, has_body ? &provider : NULL, out);
    if (stream < 0) {
        if (out)
            h2_out_free(h, out);
        return h2_fail(L, stream);
    }
    lua_pushinteger(L, stream);
    return 1;
}

/* session:send(stream, data, eof) -> bytes still buffered (nil: the stream is gone) */
static int h2_send(lua_State *L) {
    H2 *h = h2_check(L);
    int32_t stream = (int32_t)luaL_checkinteger(L, 2);
    size_t length;
    const char *data = luaL_optlstring(L, 3, "", &length);
    int eof = lua_toboolean(L, 4);
    H2Out *out = nghttp2_session_get_stream_user_data(h->s, stream);
    if (!out) {
        /* (a request not sent yet: its buffer is found through the list) */
        return 0;
    }
    if (length > 0) {
        /* What was sent leaves the buffer before it grows: a peer that
         * never lets it empty keeps it at the unsent bytes, not the body. */
        if (out->off > 0 && (out->off == out->len || out->len + length > out->cap)) {
            memmove(out->buf, out->buf + out->off, out->len - out->off);
            out->len -= out->off;
            out->off = 0;
        }
        if (out->len + length > out->cap) {
            size_t cap = out->cap ? out->cap : 16384;
            while (cap < out->len + length)
                cap *= 2;
            char *buf = realloc(out->buf, cap);
            if (!buf)
                return luaL_error(L, "http2: out of memory");
            out->buf = buf;
            out->cap = cap;
        }
        memcpy(out->buf + out->len, data, length);
        out->len += length;
    }
    if (eof)
        out->eof = 1;
    nghttp2_session_resume_data(h->s, stream);
    lua_pushinteger(L, (lua_Integer)(out->len - out->off));
    return 1;
}

/* session:consume(stream, n): the application took n bytes (flow control). */
static int h2_consume(lua_State *L) {
    H2 *h = h2_check(L);
    int32_t stream = (int32_t)luaL_checkinteger(L, 2);
    lua_Integer n = luaL_checkinteger(L, 3);
    if (n > 0)
        nghttp2_session_consume(h->s, stream, (size_t)n);
    return 0;
}

static int h2_rst(lua_State *L) {
    H2 *h = h2_check(L);
    nghttp2_submit_rst_stream(h->s, NGHTTP2_FLAG_NONE, (int32_t)luaL_checkinteger(L, 2),
                              (uint32_t)luaL_optinteger(L, 3, NGHTTP2_INTERNAL_ERROR));
    return 0;
}

static int h2_goaway(lua_State *L) {
    H2 *h = h2_check(L);
    nghttp2_session_terminate_session(h->s, (uint32_t)luaL_optinteger(L, 2, NGHTTP2_NO_ERROR));
    return 0;
}

static int h2_want(lua_State *L) {
    H2 *h = h2_check(L);
    lua_pushboolean(L, nghttp2_session_want_read(h->s));
    lua_pushboolean(L, nghttp2_session_want_write(h->s));
    return 2;
}

static int h2_gc(lua_State *L) {
    H2 *h = luaL_checkudata(L, 1, SESSION_META);
    if (h->s) {
        h->L = NULL;
        nghttp2_session_del(h->s);
        h->s = NULL;
    }
    while (h->outs)
        h2_out_free(h, h->outs);
    if (h->header_list != LUA_NOREF) {
        luaL_unref(L, LUA_REGISTRYINDEX, h->header_list);
        h->header_list = LUA_NOREF;
    }
    return 0;
}

/* session("server" | "client", {max_header_bytes, max_fields, max_streams, window}) */
static int h2_new(lua_State *L) {
    static const char *const roles[] = {"server", "client", NULL};
    int role = luaL_checkoption(L, 1, NULL, roles);
    luaL_checktype(L, 2, LUA_TTABLE);
    lua_getfield(L, 2, "max_header_bytes");
    lua_getfield(L, 2, "max_fields");
    lua_getfield(L, 2, "max_streams");
    lua_getfield(L, 2, "window");
    lua_Integer header_bytes = luaL_optinteger(L, -4, 65536), fields = luaL_optinteger(L, -3, 100),
                streams = luaL_optinteger(L, -2, 100), window = luaL_optinteger(L, -1, 65535);
    lua_pop(L, 4);
    H2 *h = lua_newuserdata(L, sizeof *h);
    memset(h, 0, sizeof *h);
    h->header_list = LUA_NOREF;
    h->max_header_bytes = (size_t)header_bytes;
    h->max_fields = (int)fields;
    luaL_getmetatable(L, SESSION_META);
    lua_setmetatable(L, -2);
    nghttp2_session_callbacks *callbacks;
    if (nghttp2_session_callbacks_new(&callbacks) != 0)
        return luaL_error(L, "http2: out of memory");
    nghttp2_session_callbacks_set_on_begin_headers_callback(callbacks, h2_on_begin_headers);
    nghttp2_session_callbacks_set_on_header_callback(callbacks, h2_on_header);
    nghttp2_session_callbacks_set_on_frame_recv_callback(callbacks, h2_on_frame_recv);
    nghttp2_session_callbacks_set_on_data_chunk_recv_callback(callbacks, h2_on_data_chunk);
    nghttp2_session_callbacks_set_on_stream_close_callback(callbacks, h2_on_stream_close);
    nghttp2_option *option;
    if (nghttp2_option_new(&option) != 0) {
        nghttp2_session_callbacks_del(callbacks);
        return luaL_error(L, "http2: out of memory");
    }
    /* Request bodies are acknowledged as the application reads them: a
     * peer cannot push more than the windows hold. */
    nghttp2_option_set_no_auto_window_update(option, 1);
    nghttp2_option_set_max_settings(option, 32);
    nghttp2_option_set_max_continuations(option, 8);
    int rv = role == 0 ? nghttp2_session_server_new3(&h->s, callbacks, h, option, NULL)
                       : nghttp2_session_client_new3(&h->s, callbacks, h, option, NULL);
    nghttp2_option_del(option);
    nghttp2_session_callbacks_del(callbacks);
    if (rv != 0)
        return luaL_error(L, "http2: %s", nghttp2_strerror(rv));
    nghttp2_settings_entry settings[] = {
        {NGHTTP2_SETTINGS_MAX_CONCURRENT_STREAMS, (uint32_t)streams},
        {NGHTTP2_SETTINGS_INITIAL_WINDOW_SIZE, (uint32_t)window},
        {NGHTTP2_SETTINGS_MAX_HEADER_LIST_SIZE, (uint32_t)header_bytes},
        {NGHTTP2_SETTINGS_ENABLE_PUSH, 0},
    };
    int nsettings = role == 0 ? 3 : 4;
    nghttp2_submit_settings(h->s, NGHTTP2_FLAG_NONE, settings, (size_t)nsettings);
    /* The settings only widen each stream's window; the connection's stays 65535 bytes until it is told
     * otherwise, which would hold a download to 64 KiB per round trip. */
    if (window > 65535)
        nghttp2_session_set_local_window_size(h->s, NGHTTP2_FLAG_NONE, 0, (int32_t)window);
    return 1;
}

static int h2_library_version(lua_State *L) {
    lua_pushstring(L, nghttp2_version(0)->version_str);
    return 1;
}

int luaopen_std_http_native_h2(lua_State *L) {
    static const luaL_Reg methods[] = {{"feed", h2_feed},
                                       {"pending", h2_pending},
                                       {"submit_response", h2_submit_response},
                                       {"submit_request", h2_submit_request},
                                       {"send", h2_send},
                                       {"consume", h2_consume},
                                       {"rst", h2_rst},
                                       {"goaway", h2_goaway},
                                       {"want", h2_want},
                                       {NULL, NULL}};
    static const luaL_Reg functions[] = {{"session", h2_new}, {"version", h2_library_version}, {NULL, NULL}};
    if (luaL_newmetatable(L, SESSION_META)) {
        lua_pushcfunction(L, h2_gc);
        lua_setfield(L, -2, "__gc");
        lua_newtable(L);
        luaL_register(L, NULL, methods);
        lua_setfield(L, -2, "__index");
    }
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
