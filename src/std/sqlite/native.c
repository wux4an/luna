/*
 *  ______________________________________
 * / luna/src/std/sqlite/native.c         \
 * |                                      |
 * | @std.sqlite core: SQLite connections |
 * | and statements                       |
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

#include "std/errors.h"
#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"

#include "sqlite3.h"

#include <ctype.h>
#include <pthread.h>
#include <math.h>
#include <stdint.h>
#include <string.h>
#include <strings.h>
#include <time.h>

/* The core of @std.sqlite (internals/specs/std-sqlite.md): SQLite's
 * amalgamation (deps/sqlite/) behind connections and statements. Values
 * are bound and pushed here, by the spec's table; rows are built here;
 * sqlite.lua holds the API, the options, the cache and transactions.
 *
 * Lifetimes: a statement's environment holds its connection, so a
 * connection outlives its statements; a connection's environment holds a
 * weak table of its statements, finalized by close(). Connections close
 * with sqlite3_close_v2, so a statement finalized later (by its __gc)
 * never touches freed memory. */

#define CONN_META "luna.sqlite.connection"
#define STMT_META "luna.sqlite.statement"
#define BLOB_META "luna.sqlite.blob"
#define NULL_META "luna.sqlite.null"

/* The largest integer a Lua number holds exactly, both ways. */
#define SAFE_INT 9007199254740991LL

typedef struct {
    sqlite3 *db;
    /* While a statement steps: the Lua state stepping it, for SQL
     * functions written in Lua; `stepping` counts nested steps (close()
     * raises meanwhile). */
    lua_State *L;
    int stepping;
    /* `timeout`: how long a step may run (ms, 0: no limit) and when the
     * current one must end (monotonic ms). */
    double timeout;
    double deadline;
    int untrusted; /* the authorizer and VACUUM check are on */
    int trusted;   /* the program's own statement (backup): checks skipped */
} Conn;

static int starts_with_vacuum(const char *sql, const char *end);

/* An SQL function written in Lua: found in its connection's functions
 * table by `key` ("name/args"). */
typedef struct {
    Conn *conn;
    char key[1];
} Func;

typedef struct {
    sqlite3_stmt *stmt;
    Conn *conn;
    int named;    /* parameters are :name, @name or $name (else ? and ?NNN) */
    int params;   /* sqlite3_bind_parameter_count */
    int columns;
    int array;    /* rows as arrays */
    int running;  /* inside sqlite3_step: no reset, bind or finalize */
    int fresh;    /* reset since its last row: names and deadline renewed */
    double deadline; /* this run's (0: none) */
} Stmt;

/* Errors --------------------------------------------------------------------------- */

static const char *constraint_kind(int rc) {
    switch (rc) {
    case SQLITE_CONSTRAINT_UNIQUE: return "unique";
    case SQLITE_CONSTRAINT_PRIMARYKEY: return "primary_key";
    case SQLITE_CONSTRAINT_FOREIGNKEY: return "foreign_key";
    case SQLITE_CONSTRAINT_NOTNULL: return "not_null";
    case SQLITE_CONSTRAINT_CHECK: return "check";
    case SQLITE_CONSTRAINT_DATATYPE: return "datatype";
    case SQLITE_CONSTRAINT_TRIGGER: return "trigger";
    case SQLITE_CONSTRAINT_ROWID: return "rowid";
    case SQLITE_CONSTRAINT_FUNCTION: return "function";
    default: return NULL;
    }
}

/* nil, "<func>: <message>", code, detail for SQLite's result `rc`
 * (extended); `prefix` (may be NULL) goes before SQLite's message.
 * Returns 4. */
static int fail_rc(lua_State *L, const char *func, sqlite3 *db, int rc, const char *prefix) {
    const char *code = "io", *detail = NULL;
    int err = db ? sqlite3_system_errno(db) : 0;
    switch (rc & 0xff) {
    case SQLITE_CONSTRAINT: code = "constraint"; detail = constraint_kind(rc); break;
    case SQLITE_MISMATCH: code = "constraint"; detail = "datatype"; break;
    case SQLITE_BUSY: case SQLITE_LOCKED: code = "busy"; break;
    case SQLITE_READONLY: code = "read_only"; break;
    case SQLITE_INTERRUPT: code = "timeout"; break;
    case SQLITE_TOOBIG: code = "too_long"; break;
    case SQLITE_NOMEM: code = "memory"; break;
    case SQLITE_PERM: case SQLITE_AUTH: code = "permission"; break;
    case SQLITE_FULL: code = "no_space"; break;
    case SQLITE_CANTOPEN: code = err ? luna_std_errno_code(err) : "not_found"; break;
    case SQLITE_IOERR: code = err ? luna_std_errno_code(err) : "io"; break;
    case SQLITE_CORRUPT: case SQLITE_NOTADB: code = "invalid"; detail = "corrupt"; break;
    case SQLITE_ERROR: case SQLITE_SCHEMA: case SQLITE_RANGE: case SQLITE_ABORT: case SQLITE_MISUSE:
        code = "invalid";
        detail = "sql";
        break;
    default: break;
    }
    const char *message = db ? sqlite3_errmsg(db) : sqlite3_errstr(rc);
    if (prefix)
        luna_std_fail(L, func, code, "%s%s", prefix, message);
    else
        luna_std_fail(L, func, code, "%s", message);
    if (detail)
        lua_pushstring(L, detail);
    else
        lua_pushnil(L);
    return 4;
}

/* Values --------------------------------------------------------------------------- */

/* Whether s[0..len) is UTF-8 as decoders check it, without NUL. */
static int text_ok(const unsigned char *s, size_t len) {
    size_t i = 0;
    while (i < len) {
        unsigned c = s[i];
        if (c == 0)
            return 0;
        if (c < 0x80) {
            i++;
            continue;
        }
        size_t n;
        unsigned lo = 0x80, hi = 0xBF;
        if (c >= 0xC2 && c <= 0xDF)
            n = 2;
        else if (c >= 0xE0 && c <= 0xEF) {
            n = 3;
            if (c == 0xE0) lo = 0xA0;
            else if (c == 0xED) hi = 0x9F;
        } else if (c >= 0xF0 && c <= 0xF4) {
            n = 4;
            if (c == 0xF0) lo = 0x90;
            else if (c == 0xF4) hi = 0x8F;
        } else
            return 0;
        if (i + n > len)
            return 0;
        for (size_t j = 1; j < n; j++) {
            unsigned b = s[i + j];
            if (j == 1 ? (b < lo || b > hi) : (b < 0x80 || b > 0xBF))
                return 0;
        }
        i += n;
    }
    return 1;
}

static int is_meta(lua_State *L, int index, const char *meta) {
    if (!lua_getmetatable(L, index))
        return 0;
    luaL_getmetatable(L, meta);
    int same = lua_rawequal(L, -1, -2);
    lua_pop(L, 2);
    return same;
}

/* Binds the value at `index` to parameter `i`; raises for a value that
 * cannot be one (`what` names it in the message). */
static int bind_value(lua_State *L, sqlite3_stmt *st, int i, int index, const char *what) {
    switch (lua_type(L, index)) {
    case LUA_TNIL:
        return sqlite3_bind_null(st, i);
    case LUA_TBOOLEAN:
        return sqlite3_bind_int(st, i, lua_toboolean(L, index));
    case LUA_TNUMBER: {
        double d = lua_tonumber(L, index);
        if (isnan(d))
            return luaL_error(L, "sqlite: %s: NaN cannot be a value", what);
        if (d == floor(d) && fabs(d) <= (double)SAFE_INT && !(d == 0 && signbit(d)))
            return sqlite3_bind_int64(st, i, (sqlite3_int64)d);
        return sqlite3_bind_double(st, i, d);
    }
    case LUA_TSTRING: {
        size_t len;
        const char *s = lua_tolstring(L, index, &len);
        if (text_ok((const unsigned char *)s, len))
            return sqlite3_bind_text64(st, i, s, len, SQLITE_TRANSIENT, SQLITE_UTF8);
        return sqlite3_bind_blob64(st, i, s, len, SQLITE_TRANSIENT);
    }
    case LUA_TUSERDATA: {
        const luna_int64 *x = luna_int64_test(L, index);
        if (x) {
            if (x->is_unsigned && x->bits > (uint64_t)INT64_MAX)
                return luaL_error(L, "sqlite: %s: an unsigned int64 past 2^63 cannot be a value", what);
            return sqlite3_bind_int64(st, i, (sqlite3_int64)x->bits);
        }
        if (is_meta(L, index, NULL_META))
            return sqlite3_bind_null(st, i);
        if (is_meta(L, index, BLOB_META)) {
            lua_getfenv(L, index);
            lua_rawgeti(L, -1, 1);
            size_t len;
            const char *s = lua_tolstring(L, -1, &len);
            int rc = sqlite3_bind_blob64(st, i, s ? s : "", len, SQLITE_TRANSIENT);
            lua_pop(L, 2);
            return rc;
        }
        break;
    }
    default:
        break;
    }
    return luaL_error(L, "sqlite: %s: a %s cannot be a value", what, luaL_typename(L, index));
}

static void push_column(lua_State *L, sqlite3_stmt *st, int i) {
    switch (sqlite3_column_type(st, i)) {
    case SQLITE_INTEGER: {
        sqlite3_int64 v = sqlite3_column_int64(st, i);
        if (v >= -SAFE_INT && v <= SAFE_INT)
            lua_pushnumber(L, (lua_Number)v);
        else
            luna_int64_push(L, (uint64_t)v, 0);
        break;
    }
    case SQLITE_FLOAT:
        lua_pushnumber(L, sqlite3_column_double(st, i));
        break;
    case SQLITE_TEXT:
        lua_pushlstring(L, (const char *)sqlite3_column_text(st, i), (size_t)sqlite3_column_bytes(st, i));
        break;
    case SQLITE_BLOB: {
        const void *p = sqlite3_column_blob(st, i);
        lua_pushlstring(L, p ? (const char *)p : "", (size_t)sqlite3_column_bytes(st, i));
        break;
    }
    default:
        lua_pushnil(L);
        break;
    }
}

/* version() -> "3.54.0" */
static int sqlite_version(lua_State *L) {
    lua_pushstring(L, sqlite3_libversion());
    return 1;
}

/* blob(s): a value bound as BLOB */
static int sq_blob(lua_State *L) {
    luaL_checkstring(L, 1);
    lua_newuserdata(L, 1);
    luaL_getmetatable(L, BLOB_META);
    lua_setmetatable(L, -2);
    lua_createtable(L, 1, 0);
    lua_pushvalue(L, 1);
    lua_rawseti(L, -2, 1);
    lua_setfenv(L, -2);
    return 1;
}

/* Steps --------------------------------------------------------------------------- */

typedef struct {
    lua_State *L;
    double deadline;
} Saved;

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1e6;
}

/* Before a step on `c` from `L`: functions written in Lua run in this
 * state; the outermost step's `deadline` (0: none) is the one checked. */
static Saved step_begin(lua_State *L, Conn *c, double deadline) {
    Saved saved = {c->L, c->deadline};
    if (c->stepping == 0)
        c->deadline = deadline;
    c->L = L;
    c->stepping++;
    return saved;
}

static void step_end(Conn *c, Saved saved) {
    c->L = saved.L;
    c->deadline = saved.deadline;
    c->stepping--;
}

static double deadline_of(Conn *c) {
    return c->timeout > 0 ? now_ms() + c->timeout : 0;
}

/* Connections ---------------------------------------------------------------------- */

static Conn *check_conn(lua_State *L, int index) {
    Conn *c = (Conn *)luaL_checkudata(L, index, CONN_META);
    if (!c->db)
        luaL_error(L, "sqlite: the connection is closed");
    return c;
}

/* open(path, readonly, create, func) -> connection | nil, message, code, detail */
static int sq_open(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    int readonly = lua_toboolean(L, 2), create = lua_toboolean(L, 3);
    const char *func = luaL_optstring(L, 4, "sqlite.open");
    int flags = SQLITE_OPEN_EXRESCODE | (readonly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE);
    if (!readonly && create)
        flags |= SQLITE_OPEN_CREATE;
    Conn *c = (Conn *)lua_newuserdata(L, sizeof(Conn));
    c->db = NULL;
    c->L = NULL;
    c->stepping = 0;
    c->timeout = 0;
    c->deadline = 0;
    c->untrusted = 0;
    c->trusted = 0;
    luaL_getmetatable(L, CONN_META);
    lua_setmetatable(L, -2);
    lua_createtable(L, 0, 2);
    lua_newtable(L); /* statements, weak keys */
    lua_createtable(L, 0, 1);
    lua_pushliteral(L, "k");
    lua_setfield(L, -2, "__mode");
    lua_setmetatable(L, -2);
    lua_setfield(L, -2, "statements");
    lua_newtable(L);
    lua_setfield(L, -2, "functions");
    lua_setfenv(L, -2);
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(path, &db, flags, NULL);
    if (rc != SQLITE_OK) {
        lua_pushfstring(L, "%s: ", path);
        int n = fail_rc(L, func, db, rc, lua_tostring(L, -1));
        sqlite3_close_v2(db);
        return n;
    }
    c->db = db;
    sqlite3_db_config(db, SQLITE_DBCONFIG_DEFENSIVE, 1, (int *)0);
    sqlite3_db_config(db, SQLITE_DBCONFIG_TRUSTED_SCHEMA, 0, (int *)0);
    return 1;
}

/* The heap limit of untrusted connections is process-wide: on while one
 * is open, the previous limit back when the last one closes. */
static pthread_mutex_t heap_lock = PTHREAD_MUTEX_INITIALIZER;
static int heap_users;
static sqlite3_int64 heap_before;
#define UNTRUSTED_HEAP (64 * 1024 * 1024)

static void heap_acquire(void) {
    pthread_mutex_lock(&heap_lock);
    if (heap_users++ == 0) {
        heap_before = sqlite3_hard_heap_limit64(-1);
        if (heap_before == 0 || heap_before > UNTRUSTED_HEAP)
            sqlite3_hard_heap_limit64(UNTRUSTED_HEAP);
    }
    pthread_mutex_unlock(&heap_lock);
}

static void heap_release(Conn *c) {
    if (!c->untrusted)
        return;
    c->untrusted = 0;
    pthread_mutex_lock(&heap_lock);
    if (--heap_users == 0)
        sqlite3_hard_heap_limit64(heap_before);
    pthread_mutex_unlock(&heap_lock);
}

/* Finalizes every statement of the connection at `index` (its environment). */
static void finalize_all(lua_State *L, int index) {
    lua_getfenv(L, index);
    lua_getfield(L, -1, "statements");
    lua_pushnil(L);
    while (lua_next(L, -2)) {
        lua_pop(L, 1);
        Stmt *s = (Stmt *)lua_touserdata(L, -1);
        if (s && s->stmt) {
            sqlite3_finalize(s->stmt);
            s->stmt = NULL;
        }
    }
    lua_pop(L, 2);
}

/* conn:close(): every statement finalized, then closed; twice is fine */
static int conn_close(lua_State *L) {
    Conn *c = (Conn *)luaL_checkudata(L, 1, CONN_META);
    if (c->stepping)
        return luaL_error(L, "sqlite: close: inside a statement (an SQL function cannot close its connection)");
    if (c->db) {
        finalize_all(L, 1);
        sqlite3_close_v2(c->db);
        c->db = NULL;
        heap_release(c);
    }
    return 0;
}

static int conn_gc(lua_State *L) {
    Conn *c = (Conn *)luaL_checkudata(L, 1, CONN_META);
    if (c->db) {
        sqlite3_close_v2(c->db); /* a zombie until its statements are finalized */
        c->db = NULL;
        heap_release(c);
    }
    return 0;
}

/* conn:busy_timeout(ms), clamped to what SQLite holds */
static int conn_busy_timeout(lua_State *L) {
    Conn *c = check_conn(L, 1);
    double ms = luaL_checknumber(L, 2);
    sqlite3_busy_timeout(c->db, ms >= 2147483647.0 ? 2147483647 : (int)ms);
    return 0;
}

/* conn:changes() -> number */
static int conn_changes(lua_State *L) {
    lua_pushnumber(L, (lua_Number)sqlite3_changes64(check_conn(L, 1)->db));
    return 1;
}

/* conn:last_id() -> number | int64 */
static int conn_last_id(lua_State *L) {
    sqlite3_int64 v = sqlite3_last_insert_rowid(check_conn(L, 1)->db);
    if (v >= -SAFE_INT && v <= SAFE_INT)
        lua_pushnumber(L, (lua_Number)v);
    else
        luna_int64_push(L, (uint64_t)v, 0);
    return 1;
}

/* conn:autocommit() -> whether no transaction is open */
static int conn_autocommit(lua_State *L) {
    lua_pushboolean(L, sqlite3_get_autocommit(check_conn(L, 1)->db));
    return 1;
}

/* conn:closed() -> boolean */
static int conn_closed(lua_State *L) {
    lua_pushboolean(L, ((Conn *)luaL_checkudata(L, 1, CONN_META))->db == NULL);
    return 1;
}

/* conn:exec(script, func) -> true | nil, message, code, detail: statements
 * one by one, rows discarded; a statement taking values is invalid; a
 * transaction the script opened is rolled back on a failure. */
static int conn_exec(lua_State *L) {
    Conn *c = check_conn(L, 1);
    size_t len;
    const char *sql = luaL_checklstring(L, 2, &len);
    const char *func = luaL_optstring(L, 3, "sqlite.exec");
    const char *end = sql + len;
    int was_autocommit = sqlite3_get_autocommit(c->db);
    int index = 0;
    while (sql < end) {
        sqlite3_stmt *st = NULL;
        const char *tail = NULL;
        int rc = sqlite3_prepare_v2(c->db, sql, (int)(end - sql), &st, &tail);
        if (rc == SQLITE_OK && !st)
            break; /* only whitespace or comments left */
        index++;
        if (rc == SQLITE_OK && c->untrusted && !c->trusted && starts_with_vacuum(sql, tail)) {
            sqlite3_finalize(st);
            luna_std_fail(L, func, "permission", "statement %d: VACUUM is refused on an untrusted connection", index);
            lua_pushnil(L);
            return 4;
        }
        char prefix[48];
        snprintf(prefix, sizeof prefix, "statement %d: ", index);
        if (rc == SQLITE_OK && sqlite3_bind_parameter_count(st) > 0) {
            sqlite3_finalize(st);
            st = NULL;
            luna_std_fail(L, func, "invalid", "statement %d takes values (exec runs SQL without them: use run)", index);
            lua_pushliteral(L, "sql");
            rc = -1;
        }
        if (rc == SQLITE_OK) {
            Saved saved = step_begin(L, c, deadline_of(c));
            do
                rc = sqlite3_step(st);
            while (rc == SQLITE_ROW);
            step_end(c, saved);
            if (rc == SQLITE_DONE)
                rc = SQLITE_OK;
            else
                rc = sqlite3_extended_errcode(c->db);
        }
        if (rc != SQLITE_OK) {
            if (rc != -1)
                fail_rc(L, func, c->db, rc, prefix);
            if (st)
                sqlite3_finalize(st);
            if (was_autocommit && !sqlite3_get_autocommit(c->db))
                sqlite3_exec(c->db, "ROLLBACK", NULL, NULL, NULL);
            return 4;
        }
        sqlite3_finalize(st);
        sql = tail;
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* Limits --------------------------------------------------------------------------- */

/* SQLite calls this every few thousand instructions: past the deadline,
 * the statement is interrupted (SQLITE_INTERRUPT: "timeout"). */
static int progress(void *data) {
    Conn *c = (Conn *)data;
    return c->stepping && c->deadline > 0 && now_ms() > c->deadline;
}

/* conn:timeout(seconds) (0: none) */
static int conn_timeout(lua_State *L) {
    Conn *c = check_conn(L, 1);
    c->timeout = luaL_checknumber(L, 2) * 1000.0;
    sqlite3_progress_handler(c->db, c->timeout > 0 ? 1000 : 0, c->timeout > 0 ? progress : NULL, c);
    return 0;
}

/* conn:interrupt(): the running statement stops ("timeout") */
static int conn_interrupt(lua_State *L) {
    sqlite3_interrupt(check_conn(L, 1)->db);
    return 0;
}

/* The authorizer of an untrusted connection: no ATTACH or DETACH, and
 * PRAGMAs only read (a value given is a setting). */
static int authorize(void *data, int action, const char *a, const char *b, const char *db, const char *trigger) {
    Conn *c = (Conn *)data;
    (void)db;
    (void)trigger;
    if (c->trusted)
        return SQLITE_OK;
    switch (action) {
    case SQLITE_ATTACH:
    case SQLITE_DETACH:
        return SQLITE_DENY;
    case SQLITE_PRAGMA: {
        /* only reading, and only pragmas that do nothing when read */
        static const char *const readable[] = {
            "application_id", "busy_timeout", "cache_size", "collation_list", "compile_options",
            "data_version", "database_list", "encoding", "foreign_key_check", "foreign_key_list",
            "foreign_keys", "freelist_count", "function_list", "index_info", "index_list",
            "index_xinfo", "integrity_check", "journal_mode", "module_list", "page_count",
            "page_size", "pragma_list", "quick_check", "schema_version", "synchronous",
            "table_info", "table_list", "table_xinfo", "trusted_schema", "user_version", NULL,
        };
        if (b)
            return SQLITE_DENY;
        for (int i = 0; readable[i]; i++)
            if (a && sqlite3_stricmp(a, readable[i]) == 0)
                return SQLITE_OK;
        return SQLITE_DENY;
    }
    default:
        return SQLITE_OK;
    }
}

/* Whether `sql` starts (after spaces and comments) with VACUUM, which the
 * authorizer does not see and which writes files (VACUUM INTO). */
static int starts_with_vacuum(const char *sql, const char *end) {
    while (sql < end) {
        if (isspace((unsigned char)*sql))
            sql++;
        else if (sql + 1 < end && sql[0] == '-' && sql[1] == '-') {
            while (sql < end && *sql != '\n')
                sql++;
        } else if (sql + 1 < end && sql[0] == '/' && sql[1] == '*') {
            sql += 2;
            while (sql + 1 < end && !(sql[0] == '*' && sql[1] == '/'))
                sql++;
            sql += 2;
        } else
            break;
    }
    return end - sql >= 6 && strncasecmp(sql, "vacuum", 6) == 0 &&
           (end - sql == 6 || !(isalnum((unsigned char)sql[6]) || sql[6] == '_'));
}

/* conn:untrusted(): security.html's measures for SQL or a file from
 * elsewhere (the file checks are sqlite.lua's, at open) */
static int conn_untrusted(lua_State *L) {
    Conn *c = check_conn(L, 1);
    static const struct {
        int id, value;
    } limits[] = {
        {SQLITE_LIMIT_LENGTH, 16 * 1024 * 1024}, {SQLITE_LIMIT_SQL_LENGTH, 100000},
        {SQLITE_LIMIT_EXPR_DEPTH, 10},           {SQLITE_LIMIT_COMPOUND_SELECT, 3},
        {SQLITE_LIMIT_ATTACHED, 0},              {SQLITE_LIMIT_TRIGGER_DEPTH, 10},
        {SQLITE_LIMIT_LIKE_PATTERN_LENGTH, 50},  {SQLITE_LIMIT_VARIABLE_NUMBER, 1000},
    };
    for (size_t i = 0; i < sizeof limits / sizeof limits[0]; i++)
        sqlite3_limit(c->db, limits[i].id, limits[i].value);
    if (!c->untrusted)
        heap_acquire();
    sqlite3_set_authorizer(c->db, authorize, c);
    c->untrusted = 1;
    return 0;
}

/* conn:trusted(on): the program's own statements (a backup) skip the
 * untrusted checks while on */
static int conn_trusted(lua_State *L) {
    Conn *c = check_conn(L, 1);
    c->trusted = lua_toboolean(L, 2);
    if (c->untrusted) /* VACUUM INTO attaches its target */
        sqlite3_limit(c->db, SQLITE_LIMIT_ATTACHED, c->trusted ? 1 : 0);
    return 0;
}

/* Statements ----------------------------------------------------------------------- */

static Stmt *check_stmt(lua_State *L, int index) {
    Stmt *s = (Stmt *)luaL_checkudata(L, index, STMT_META);
    if (!s->stmt)
        luaL_error(L, "sqlite: the statement is closed (or its connection)");
    return s;
}

/* The statement at `index`, open and not running: an SQL function cannot
 * reset, rebind or finalize the statement that is calling it. */
static Stmt *check_idle(lua_State *L, int index, const char *what) {
    Stmt *s = check_stmt(L, index);
    if (s->running)
        luaL_error(L, "sqlite: %s: the statement is running (an SQL function cannot %s the statement calling it)",
                   what, what);
    return s;
}

/* (Re)reads the column names of the statement userdata at `ud` into its
 * environment: after prepare, and after the first row of each run (SQLite
 * re-prepares a statement when the schema changed). 0, or pushes nil,
 * message, "invalid", "columns" and returns 4 for two columns of one name
 * (unless rows are arrays). */
static int load_names(lua_State *L, Stmt *s, int ud, const char *func) {
    int columns = sqlite3_column_count(s->stmt);
    lua_createtable(L, columns, 0);
    int names = lua_gettop(L);
    lua_newtable(L);
    int seen = lua_gettop(L);
    for (int i = 0; i < columns; i++) {
        const char *name = sqlite3_column_name(s->stmt, i);
        lua_pushstring(L, name ? name : "");
        lua_pushvalue(L, -1);
        lua_rawget(L, seen);
        if (!lua_isnil(L, -1) && !s->array) {
            lua_pushnil(L);
            lua_pushfstring(L, "%s: two columns named %s (alias one with AS, or prepare with array = true)", func,
                            lua_tostring(L, -3));
            lua_pushliteral(L, "invalid");
            lua_pushliteral(L, "columns");
            return 4;
        }
        lua_pop(L, 1);
        lua_pushvalue(L, -1);
        lua_pushboolean(L, 1);
        lua_rawset(L, seen);
        lua_rawseti(L, names, i + 1);
    }
    lua_pop(L, 1); /* seen */
    lua_getfenv(L, ud);
    lua_pushvalue(L, names);
    lua_setfield(L, -2, "names");
    lua_pop(L, 2);
    s->columns = columns;
    return 0;
}

/* conn:prepare(sql, persistent, array, func) -> statement | nil, message,
 * code, detail; raises for more than one statement, none, or parameters
 * that mix ? and names. */
static int conn_prepare(lua_State *L) {
    Conn *c = check_conn(L, 1);
    size_t len;
    const char *sql = luaL_checklstring(L, 2, &len);
    int persistent = lua_toboolean(L, 3), array = lua_toboolean(L, 4);
    const char *func = luaL_optstring(L, 5, "sqlite.prepare");
    if (c->untrusted && !c->trusted && starts_with_vacuum(sql, sql + len))
        return luna_std_fail(L, func, "permission", "VACUUM is refused on an untrusted connection");
    sqlite3_stmt *st = NULL;
    const char *tail = NULL;
    int rc = sqlite3_prepare_v3(c->db, sql, (int)len, persistent ? SQLITE_PREPARE_PERSISTENT : 0, &st, &tail);
    if (rc != SQLITE_OK)
        return fail_rc(L, func, c->db, rc, NULL);
    if (!st)
        return luaL_error(L, "%s: no SQL statement in %s", func, lua_tostring(L, 2));
    if (tail && tail < sql + len) {
        sqlite3_stmt *next = NULL;
        rc = sqlite3_prepare_v2(c->db, tail, (int)(sql + len - tail), &next, NULL);
        if (next || rc != SQLITE_OK) {
            sqlite3_finalize(next);
            sqlite3_finalize(st);
            return luaL_error(L, "%s: one statement expected (several are exec's)", func);
        }
    }
    int params = sqlite3_bind_parameter_count(st), named = 0, positional = 0;
    for (int i = 1; i <= params; i++) {
        const char *name = sqlite3_bind_parameter_name(st, i);
        if (!name || name[0] == '?')
            positional = 1;
        else
            named = 1;
    }
    if (named && positional) {
        sqlite3_finalize(st);
        return luaL_error(L, "%s: the statement mixes ? and named parameters", func);
    }
    Stmt *s = (Stmt *)lua_newuserdata(L, sizeof(Stmt));
    s->stmt = st;
    s->conn = c;
    s->named = named;
    s->params = params;
    s->columns = 0;
    s->array = array;
    s->running = 0;
    s->fresh = 1;
    s->deadline = 0;
    luaL_getmetatable(L, STMT_META);
    lua_setmetatable(L, -2);
    int ud = lua_gettop(L);
    lua_createtable(L, 0, 2);
    lua_pushvalue(L, 1);
    lua_setfield(L, -2, "conn");
    lua_setfenv(L, ud);
    if (load_names(L, s, ud, func) != 0) {
        sqlite3_finalize(st);
        s->stmt = NULL;
        return 4;
    }
    /* the connection's weak list, for close() */
    lua_getfenv(L, 1);
    lua_getfield(L, -1, "statements");
    lua_pushvalue(L, ud);
    lua_pushboolean(L, 1);
    lua_rawset(L, -3);
    lua_pop(L, 2);
    return 1;
}

/* st:bind(func, ...) -> true | nil, message, code, detail: positional
 * values, or one table of named ones (every parameter given, no key
 * without one); raises on a mismatch or a value that cannot be one. */
static int st_bind(lua_State *L) {
    Stmt *s = check_idle(L, 1, "bind");
    const char *func = luaL_checkstring(L, 2);
    int n = lua_gettop(L) - 2;
    sqlite3_reset(s->stmt);
    sqlite3_clear_bindings(s->stmt);
    s->fresh = 1;
    if (s->named) {
        if (n != 1 || !lua_istable(L, 3))
            return luaL_error(L, "%s: named parameters take one table of values", func);
        for (int i = 1; i <= s->params; i++) {
            const char *name = sqlite3_bind_parameter_name(s->stmt, i);
            lua_getfield(L, 3, name + 1);
            if (lua_isnil(L, -1))
                return luaL_error(L, "%s: no value for %s (an intended NULL is sqlite.null)", func, name);
            int rc = bind_value(L, s->stmt, i, lua_gettop(L), name);
            if (rc != SQLITE_OK) {
                sqlite3_clear_bindings(s->stmt);
                lua_pushfstring(L, "%s: ", name);
                return fail_rc(L, func, s->conn->db, rc, lua_tostring(L, -1));
            }
            lua_pop(L, 1);
        }
        lua_pushnil(L);
        while (lua_next(L, 3)) {
            lua_pop(L, 1);
            int found = 0;
            if (lua_type(L, -1) == LUA_TSTRING) {
                const char *key = lua_tostring(L, -1);
                for (int i = 1; i <= s->params && !found; i++) {
                    const char *name = sqlite3_bind_parameter_name(s->stmt, i);
                    found = strcmp(name + 1, key) == 0;
                }
            }
            if (!found) {
                if (lua_type(L, -1) == LUA_TSTRING)
                    return luaL_error(L, "%s: no parameter for the value %s", func, lua_tostring(L, -1));
                return luaL_error(L, "%s: named values take string keys, got a %s", func, luaL_typename(L, -1));
            }
        }
        lua_pushboolean(L, 1);
        return 1;
    }
    if (n != s->params)
        return luaL_error(L, "%s: the statement takes %d values, got %d", func, s->params, n);
    for (int i = 1; i <= n; i++) {
        char what[32];
        snprintf(what, sizeof what, "value %d", i);
        int rc = bind_value(L, s->stmt, i, i + 2, what);
        if (rc != SQLITE_OK) {
            sqlite3_clear_bindings(s->stmt);
            lua_pushfstring(L, "%s: ", what);
            return fail_rc(L, func, s->conn->db, rc, lua_tostring(L, -1));
        }
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* st:step(mode, func) -> row | false (done) | nil, message, code, detail.
 * mode: "row" (keyed, or an array for array statements), "value" (the
 * first column). The deadline runs from the first step of each run. */
static int st_step(lua_State *L) {
    Stmt *s = check_idle(L, 1, "step");
    const char *mode = luaL_checkstring(L, 2);
    const char *func = luaL_checkstring(L, 3);
    Conn *c = s->conn;
    if (s->fresh)
        s->deadline = deadline_of(c); /* a run's time counts from its first step */
    s->running = 1;
    Saved saved = step_begin(L, c, s->deadline);
    int rc = sqlite3_step(s->stmt);
    step_end(c, saved);
    s->running = 0;
    if (rc == SQLITE_DONE) {
        lua_pushboolean(L, 0);
        return 1;
    }
    if (rc != SQLITE_ROW) {
        rc = sqlite3_extended_errcode(c->db);
        return fail_rc(L, func, c->db, rc, NULL);
    }
    if (s->fresh) {
        s->fresh = 0;
        if (load_names(L, s, 1, func) != 0) {
            sqlite3_reset(s->stmt);
            return 4;
        }
    }
    if (mode[0] == 'v') {
        if (s->columns == 0)
            lua_pushnil(L);
        else
            push_column(L, s->stmt, 0);
        return 1;
    }
    if (s->array) {
        lua_createtable(L, s->columns, 1);
        for (int i = 0; i < s->columns; i++) {
            push_column(L, s->stmt, i);
            lua_rawseti(L, -2, i + 1);
        }
        lua_pushinteger(L, s->columns);
        lua_setfield(L, -2, "n");
        return 1;
    }
    lua_getfenv(L, 1);
    lua_getfield(L, -1, "names");
    lua_createtable(L, 0, s->columns);
    for (int i = 0; i < s->columns; i++) {
        if (sqlite3_column_type(s->stmt, i) == SQLITE_NULL)
            continue;
        lua_rawgeti(L, -2, i + 1);
        push_column(L, s->stmt, i);
        lua_rawset(L, -3);
    }
    return 1;
}

/* st:reset(): ready to run again, values cleared */
static int st_reset(lua_State *L) {
    Stmt *s = (Stmt *)luaL_checkudata(L, 1, STMT_META);
    if (s->stmt) {
        if (s->running)
            return luaL_error(L, "sqlite: reset: the statement is running (an SQL function cannot reset the statement "
                                 "calling it)");
        sqlite3_reset(s->stmt);
        sqlite3_clear_bindings(s->stmt);
        s->fresh = 1;
    }
    return 0;
}

/* st:columns() -> {{name =, type =}...}, as the statement is now */
static int st_columns(lua_State *L) {
    Stmt *s = check_stmt(L, 1);
    int columns = sqlite3_column_count(s->stmt);
    lua_createtable(L, columns, 0);
    for (int i = 0; i < columns; i++) {
        lua_createtable(L, 0, 2);
        const char *name = sqlite3_column_name(s->stmt, i);
        lua_pushstring(L, name ? name : "");
        lua_setfield(L, -2, "name");
        const char *type = sqlite3_column_decltype(s->stmt, i);
        if (type) {
            lua_pushstring(L, type);
            lua_setfield(L, -2, "type");
        }
        lua_rawseti(L, -2, i + 1);
    }
    return 1;
}

/* st:finalize(); twice is fine; raises while the statement runs */
static int st_finalize(lua_State *L) {
    Stmt *s = (Stmt *)luaL_checkudata(L, 1, STMT_META);
    if (s->stmt) {
        if (s->running)
            return luaL_error(L, "sqlite: close: the statement is running (an SQL function cannot close the statement "
                                 "calling it)");
        sqlite3_finalize(s->stmt);
        s->stmt = NULL;
    }
    return 0;
}

static int st_gc(lua_State *L) {
    Stmt *s = (Stmt *)luaL_checkudata(L, 1, STMT_META);
    if (s->stmt) {
        sqlite3_finalize(s->stmt);
        s->stmt = NULL;
    }
    return 0;
}

/* st:open() -> whether the statement and its connection are open */
static int st_open(lua_State *L) {
    Stmt *s = (Stmt *)luaL_checkudata(L, 1, STMT_META);
    lua_pushboolean(L, s->stmt != NULL);
    return 1;
}

/* st:readonly() -> whether the statement only reads */
static int st_readonly(lua_State *L) {
    lua_pushboolean(L, sqlite3_stmt_readonly(check_stmt(L, 1)->stmt));
    return 1;
}

/* conn:limit(name) -> the connection's limit */
static int conn_limit(lua_State *L) {
    Conn *c = check_conn(L, 1);
    static const char *const names[] = {"length", "sql_length", "columns", "expression_depth", "compound_select",
                                        "variables", "attached", "trigger_depth", NULL};
    static const int ids[] = {SQLITE_LIMIT_LENGTH, SQLITE_LIMIT_SQL_LENGTH, SQLITE_LIMIT_COLUMN,
                              SQLITE_LIMIT_EXPR_DEPTH, SQLITE_LIMIT_COMPOUND_SELECT, SQLITE_LIMIT_VARIABLE_NUMBER,
                              SQLITE_LIMIT_ATTACHED, SQLITE_LIMIT_TRIGGER_DEPTH};
    int which = luaL_checkoption(L, 2, NULL, names);
    lua_pushinteger(L, sqlite3_limit(c->db, ids[which], -1));
    return 1;
}

/* st:running() -> whether it is inside sqlite3_step (an SQL function's caller) */
static int st_running(lua_State *L) {
    Stmt *s = (Stmt *)luaL_checkudata(L, 1, STMT_META);
    lua_pushboolean(L, s->running);
    return 1;
}

/* Functions ------------------------------------------------------------------------ */

#define FUNCTIONS_KEY "luna.sqlite.functions"

static void push_value(lua_State *L, sqlite3_value *v) {
    switch (sqlite3_value_type(v)) {
    case SQLITE_INTEGER: {
        sqlite3_int64 n = sqlite3_value_int64(v);
        if (n >= -SAFE_INT && n <= SAFE_INT)
            lua_pushnumber(L, (lua_Number)n);
        else
            luna_int64_push(L, (uint64_t)n, 0);
        break;
    }
    case SQLITE_FLOAT:
        lua_pushnumber(L, sqlite3_value_double(v));
        break;
    case SQLITE_TEXT:
        lua_pushlstring(L, (const char *)sqlite3_value_text(v), (size_t)sqlite3_value_bytes(v));
        break;
    case SQLITE_BLOB: {
        const void *p = sqlite3_value_blob(v);
        lua_pushlstring(L, p ? (const char *)p : "", (size_t)sqlite3_value_bytes(v));
        break;
    }
    default:
        lua_pushnil(L);
        break;
    }
}

/* The function's result from the Lua value at the top, by bind's rules;
 * raises (inside the protected call) when it cannot be one. */
static void set_result(lua_State *L, sqlite3_context *ctx, const char *key) {
    int index = lua_gettop(L);
    switch (lua_type(L, index)) {
    case LUA_TNIL:
        sqlite3_result_null(ctx);
        return;
    case LUA_TBOOLEAN:
        sqlite3_result_int(ctx, lua_toboolean(L, index));
        return;
    case LUA_TNUMBER: {
        double d = lua_tonumber(L, index);
        if (isnan(d))
            break;
        if (d == floor(d) && fabs(d) <= (double)SAFE_INT && !(d == 0 && signbit(d)))
            sqlite3_result_int64(ctx, (sqlite3_int64)d);
        else
            sqlite3_result_double(ctx, d);
        return;
    }
    case LUA_TSTRING: {
        size_t len;
        const char *s = lua_tolstring(L, index, &len);
        if (text_ok((const unsigned char *)s, len))
            sqlite3_result_text64(ctx, s, len, SQLITE_TRANSIENT, SQLITE_UTF8);
        else
            sqlite3_result_blob64(ctx, s, len, SQLITE_TRANSIENT);
        return;
    }
    case LUA_TUSERDATA: {
        const luna_int64 *x = luna_int64_test(L, index);
        if (x && !(x->is_unsigned && x->bits > (uint64_t)INT64_MAX)) {
            sqlite3_result_int64(ctx, (sqlite3_int64)x->bits);
            return;
        }
        if (is_meta(L, index, NULL_META)) {
            sqlite3_result_null(ctx);
            return;
        }
        if (is_meta(L, index, BLOB_META)) {
            lua_getfenv(L, index);
            lua_rawgeti(L, -1, 1);
            size_t len;
            const char *s = lua_tolstring(L, -1, &len);
            sqlite3_result_blob64(ctx, s ? s : "", len, SQLITE_TRANSIENT);
            lua_pop(L, 2);
            return;
        }
        break;
    }
    default:
        break;
    }
    luaL_error(L, "%s returned a %s, which cannot be an SQL value", key, luaL_typename(L, index));
}

typedef struct {
    Func *f;
    sqlite3_context *ctx;
    int argc;
    sqlite3_value **argv;
} Call;

/* Inside lua_cpcall: finds the function (the connection's functions table,
 * through a weak registry map from the connection), pushes its arguments,
 * calls it and sets the result. Everything that allocates is here, under
 * protection. */
static int call_protected(lua_State *L) {
    Call *call = (Call *)lua_touserdata(L, 1);
    lua_getfield(L, LUA_REGISTRYINDEX, FUNCTIONS_KEY);
    lua_pushlightuserdata(L, call->f->conn);
    lua_rawget(L, -2);
    if (!lua_istable(L, -1))
        return luaL_error(L, "the Lua function is gone");
    lua_getfield(L, -1, call->f->key);
    if (!lua_isfunction(L, -1))
        return luaL_error(L, "the Lua function is gone");
    luaL_checkstack(L, call->argc + 2, "too many arguments");
    for (int i = 0; i < call->argc; i++)
        push_value(L, call->argv[i]);
    lua_call(L, call->argc, 1);
    set_result(L, call->ctx, call->f->key);
    return 0;
}

/* SQLite calls this for a function written in Lua: it runs protected
 * (lua_cpcall) in the Lua state stepping the statement, so an error, or
 * a yield (which Lua 5.1 refuses across this C call), becomes the
 * statement's error and never crosses SQLite's frames. */
static void call_function(sqlite3_context *ctx, int argc, sqlite3_value **argv) {
    Func *f = (Func *)sqlite3_user_data(ctx);
    lua_State *L = f->conn->L;
    if (!L) {
        sqlite3_result_error(ctx, "a Lua function called outside a statement of luna", -1);
        return;
    }
    int top = lua_gettop(L);
    Call call = {f, ctx, argc, argv};
    int rc = lua_cpcall(L, call_protected, &call);
    if (rc == LUA_ERRMEM)
        sqlite3_result_error_nomem(ctx);
    else if (rc != 0)
        sqlite3_result_error(ctx, lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : "an error in a Lua function",
                             -1);
    lua_settop(L, top);
}

/* conn:func(name, fn, args, deterministic, innocuous) */
static int conn_func(lua_State *L) {
    Conn *c = check_conn(L, 1);
    const char *name = luaL_checkstring(L, 2);
    luaL_checktype(L, 3, LUA_TFUNCTION);
    int args = (int)luaL_optinteger(L, 4, -1);
    int flags = SQLITE_UTF8 | (lua_toboolean(L, 5) ? SQLITE_DETERMINISTIC : 0) |
                (lua_toboolean(L, 6) ? SQLITE_INNOCUOUS : SQLITE_DIRECTONLY);
    const char *key = lua_pushfstring(L, "%s/%d", name, args);
    size_t len = strlen(key);
    Func *f = (Func *)sqlite3_malloc64(sizeof(Func) + len);
    if (!f)
        return luaL_error(L, "sqlite: func: out of memory");
    f->conn = c;
    memcpy(f->key, key, len + 1);
    int rc = sqlite3_create_function_v2(c->db, name, args, flags, f, call_function, NULL, NULL, sqlite3_free);
    if (rc != SQLITE_OK)
        return fail_rc(L, "sqlite.func", c->db, rc, NULL); /* (SQLite freed f) */
    /* kept in the connection's environment, never the registry: a function
     * that refers to its own connection does not keep it alive; the
     * registry maps the connection to that table weakly, for calls */
    lua_getfenv(L, 1);
    lua_getfield(L, -1, "functions");
    lua_pushvalue(L, 3);
    lua_setfield(L, -2, key);
    lua_getfield(L, LUA_REGISTRYINDEX, FUNCTIONS_KEY);
    lua_pushlightuserdata(L, c);
    lua_pushvalue(L, -3);
    lua_rawset(L, -3);
    lua_pushboolean(L, 1);
    return 1;
}

int luaopen_std_sqlite_native(lua_State *L) {
    static const luaL_Reg conn_methods[] = {
        {"close", conn_close},         {"busy_timeout", conn_busy_timeout}, {"changes", conn_changes},
        {"last_id", conn_last_id},     {"autocommit", conn_autocommit},     {"closed", conn_closed},
        {"exec", conn_exec},           {"prepare", conn_prepare},           {"func", conn_func},
        {"timeout", conn_timeout},     {"interrupt", conn_interrupt},       {"untrusted", conn_untrusted},
        {"trusted", conn_trusted},     {"limit", conn_limit},              {NULL, NULL},
    };
    static const luaL_Reg stmt_methods[] = {
        {"bind", st_bind},       {"step", st_step},         {"reset", st_reset}, {"columns", st_columns},
        {"finalize", st_finalize}, {"open", st_open},        {"running", st_running}, {"readonly", st_readonly},
        {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"version", sqlite_version}, {"open", sq_open}, {"blob", sq_blob}, {NULL, NULL},
    };
    if (luaL_newmetatable(L, CONN_META)) {
        lua_newtable(L);
        luaL_register(L, NULL, conn_methods);
        lua_setfield(L, -2, "__index");
        lua_pushcfunction(L, conn_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_pop(L, 1);
    if (luaL_newmetatable(L, STMT_META)) {
        lua_newtable(L);
        luaL_register(L, NULL, stmt_methods);
        lua_setfield(L, -2, "__index");
        lua_pushcfunction(L, st_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_pop(L, 1);
    luaL_newmetatable(L, BLOB_META);
    lua_pop(L, 1);
    lua_getfield(L, LUA_REGISTRYINDEX, FUNCTIONS_KEY);
    if (lua_isnil(L, -1)) { /* connection -> its functions table, weak values */
        lua_newtable(L);
        lua_createtable(L, 0, 1);
        lua_pushliteral(L, "v");
        lua_setfield(L, -2, "__mode");
        lua_setmetatable(L, -2);
        lua_setfield(L, LUA_REGISTRYINDEX, FUNCTIONS_KEY);
    }
    lua_pop(L, 1);
    luaL_newmetatable(L, NULL_META);
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_newuserdata(L, 1); /* sqlite.null */
    luaL_getmetatable(L, NULL_META);
    lua_setmetatable(L, -2);
    lua_setfield(L, -2, "null");
    return 1;
}
