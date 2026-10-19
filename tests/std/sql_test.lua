-- @std.sql (docs/specs/std-sql.md): tables declared in Lua, chained
-- queries, relations, writes, the pool with one writer, migrations,
-- sync and diff, over the SQLite driver included (and a fake driver
-- for the contract).
local fs = require("@std.fs")
local sql = require("@std.sql")
local test = require("@std.test")

local function temp_dir()
    return assert(fs.temp_dir({prefix = "sql-test-"}))
end

-- A driver that records what it is asked, for the contract.
local function fake_driver(log)
    local conn = {}
    function conn:run(text, values) log[#log + 1] = {"run", text, values} return {changes = 1, last_id = 7} end
    function conn:all(text, values) log[#log + 1] = {"all", text, values} return {{x = 1}} end
    function conn:exec(text) log[#log + 1] = {"exec", text} return true end
    function conn:readonly(text) return text:match("^%s*SELECT") ~= nil end
    function conn:transaction(fn) return fn(self) end
    function conn:ok() return true end
    function conn:close() log[#log + 1] = {"close"} end
    return sql.driver({
        name = "fake",
        open = function(rest, opts) log[#log + 1] = {"open", rest, opts} return conn end,
        dialect = {
            quote = function(name) return '"' .. name:gsub('"', '""') .. '"' end,
            placeholder = function() return "?" end,
            types = {id = "INTEGER PRIMARY KEY", integer = "INTEGER", number = "REAL", text = "TEXT",
                     boolean = "INTEGER", time = "TEXT", json = "TEXT", blob = "BLOB", uuid = "TEXT"},
        },
    })
end

test.describe("drivers", function()
    test("sqlite: a file, memory, raw SQL both ways", function()
        local dir = temp_dir()
        local db = assert(sql.open("sqlite:" .. dir .. "/app.db"))
        test.eq(fs.exists(dir .. "/app.db"), true)
        assert(db:sql("CREATE TABLE t (id INTEGER PRIMARY KEY, name TEXT)"))
        local r = assert(db:sql("INSERT INTO t (name) VALUES (?)", {"ana"}))
        test.eq({r.changes, r.last_id}, {1, 1})
        assert(db:sql("INSERT INTO t (name) VALUES (:name)", {name = "bea"}))
        test.eq(assert(db:sql_read("SELECT name FROM t ORDER BY id")), {{name = "ana"}, {name = "bea"}})
        test.eq(assert(db:sql_read("SELECT name FROM t WHERE id = ?", {2})), {{name = "bea"}})
        test.raises(function() db:sql_read("DELETE FROM t") end, "sql_read")
        test.raises(function() db:sql("SELECT 1") end, "sql_read")
        local _, _, code, detail = db:sql("INSERT INTO t (id, name) VALUES (1, 'x')")
        test.eq({code, detail}, {"constraint", "primary_key"})
        db:close()
        local mem = assert(sql.open("sqlite::memory:"))
        assert(mem:sql("CREATE TABLE m (x)"))
        test.eq(assert(mem:sql_read("SELECT count(*) AS n FROM m")), {{n = 0}})
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("the driver's own options pass through", function()
        local db = assert(sql.open("sqlite::memory:", {driver = {busy_timeout = 2}}))
        test.eq(assert(db:sql_read("PRAGMA busy_timeout")), {{timeout = 2000}})
    end)

    test("sql.use: a driver by its scheme", function()
        local log = {}
        sql.use(fake_driver(log))
        local db = assert(sql.open("fake:some/where", {driver = {x = 1}}))
        test.eq(log[1], {"open", "some/where", {x = 1}})
        test.eq(assert(db:sql("UPDATE t SET x = ?", {5})), {changes = 1, last_id = 7})
        test.eq(log[#log], {"run", "UPDATE t SET x = ?", {5}})
        test.eq(assert(db:sql_read("SELECT x FROM t")), {{x = 1}})
        db:close()
        test.eq(log[#log], {"close"})
    end)

    test("unknown schemes, bad URLs and bad drivers", function()
        local db, _, code = sql.open("nosuch:x")
        test.eq({db, code}, {nil, "invalid"})
        test.raises(function() sql.open("no-scheme-here") end, "scheme")
        test.raises(function() sql.open("sqlite::memory:", {nope = 1}) end, "nope")
        test.raises(function() sql.driver({name = "x"}) end, "open")
        test.raises(function() sql.driver({name = "x", open = print, dialect = {}}) end, "quote")
        test.raises(function() sql.use({}) end, "driver")
    end)
end)

local schema = require("@std.schema")

-- The tables of the spec's examples.
local function blog()
    local users = sql.table("users", {
        id = sql.id(),
        email = sql.text{unique = true, validate = schema.string({pattern = "^[^@]+@[^@]+$"})},
        name = sql.text(),
        age = sql.integer{null = true, check = "age >= 0"},
        role = sql.enum({"reader", "writer", "admin"}, {default = "reader"}),
        settings = sql.json{default = sql.json_object()},
        password_hash = sql.text{hidden = true, null = true},
        created_at = sql.time{default = sql.now},
    }, {indexes = {{"role", "created_at"}}})
    local posts = sql.table("posts", {
        id = sql.id(),
        author_id = sql.ref("users", {on_delete = "cascade"}),
        parent_id = sql.ref("posts", {null = true, on_delete = "set_null"}),
        title = sql.text(),
        published = sql.boolean{default = false},
        score = sql.number{default = 0},
        data = sql.blob{null = true},
        token = sql.uuid{default = sql.uuid_v7},
    })
    users:has_many("posts", posts, "author_id")
    posts:belongs_to("author", users, "author_id")
    return users, posts
end

test.describe("tables and DDL", function()
    test("every column type and option, in a fixed order, every constraint named", function()
        local users, posts = blog()
        local db = assert(sql.open("sqlite::memory:", {schema = {users, posts}}))
        test.eq(db:ddl(users), {
            'CREATE TABLE "users" ("id" INTEGER PRIMARY KEY, "age" INTEGER, '
            .. [["created_at" TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')), ]]
            .. '"email" TEXT NOT NULL UNIQUE, "name" TEXT NOT NULL, "password_hash" TEXT, '
            .. [["role" TEXT NOT NULL DEFAULT 'reader', "settings" TEXT NOT NULL DEFAULT '{}', ]]
            .. 'CONSTRAINT "users_age_check" CHECK (age >= 0), '
            .. [[CONSTRAINT "users_created_at_time" CHECK ("created_at" GLOB ']]
            .. [=[[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9].[0-9][0-9][0-9]Z'), ]=]
            .. [[CONSTRAINT "users_role_enum" CHECK ("role" IN ('reader', 'writer', 'admin')), ]]
            .. 'CONSTRAINT "users_settings_json" CHECK (json_valid("settings"))) STRICT',
            'CREATE INDEX "users_role_created_at_index" ON "users" ("role", "created_at")',
        })
        test.eq(db:ddl(posts), {
            'CREATE TABLE "posts" ("id" INTEGER PRIMARY KEY, '
            .. '"author_id" INTEGER NOT NULL REFERENCES "users" ("id") ON DELETE CASCADE, '
            .. '"data" BLOB, '
            .. '"parent_id" INTEGER REFERENCES "posts" ("id") ON DELETE SET NULL, '
            .. '"published" INTEGER NOT NULL DEFAULT 0, "score" REAL NOT NULL DEFAULT 0, '
            .. '"title" TEXT NOT NULL, "token" TEXT NOT NULL, '
            .. 'CONSTRAINT "posts_published_boolean" CHECK ("published" IN (0, 1)), '
            .. [[CONSTRAINT "posts_token_uuid" CHECK ("token" GLOB ']]
            .. ("[0-9a-f]"):rep(8) .. "-" .. ("[0-9a-f]"):rep(4) .. "-" .. ("[0-9a-f]"):rep(4) .. "-"
            .. ("[0-9a-f]"):rep(4) .. "-" .. ("[0-9a-f]"):rep(12) .. "')) STRICT",
        })
        -- the statements run
        for _, t in ipairs({users, posts}) do
            for _, statement in ipairs(db:ddl(t)) do assert(db:sql(statement)) end
        end
    end)

    test("table options: nulls, strict, composite keys, checks, unique and partial indexes, autoincrement", function()
        local tags = sql.table("tags", {
            post_id = sql.integer(),
            name = sql.text{null = false},
            note = sql.text(),
            weight = sql.number{index = true},
        }, {primary = {"post_id", "name"}, nulls = "implicit", strict = false,
            checks = {short = "length(name) < 20"},
            indexes = {{columns = {"name"}, unique = true, where = "note IS NOT NULL"}}})
        local log = sql.table("log", {id = sql.id{autoincrement = true}, line = sql.text()})
        local db = assert(sql.open("sqlite::memory:", {schema = {tags, log}}))
        test.eq(db:ddl(tags), {
            'CREATE TABLE "tags" ("name" TEXT NOT NULL, "post_id" INTEGER, "note" TEXT, "weight" REAL, '
            .. 'PRIMARY KEY ("post_id", "name"), CONSTRAINT "tags_short_check" CHECK (length(name) < 20))',
            'CREATE UNIQUE INDEX "tags_name_index" ON "tags" ("name") WHERE note IS NOT NULL',
            'CREATE INDEX "tags_weight_index" ON "tags" ("weight")',
        })
        test.eq(db:ddl(log)[1], 'CREATE TABLE "log" ("id" INTEGER PRIMARY KEY AUTOINCREMENT, "line" TEXT NOT NULL) STRICT')
        for _, t in ipairs({tags, log}) do
            for _, statement in ipairs(db:ddl(t)) do assert(db:sql(statement)) end
        end
    end)

    test("bad declarations raise", function()
        test.raises(function() sql.table("t", {x = sql.text{nope = 1}}) end, "nope")
        test.raises(function() sql.table("t", {x = "text"}) end, "x")
        test.raises(function() sql.table("t", {}) end, "column")
        test.raises(function() sql.table("t", {a = sql.id(), b = sql.id()}) end, "id")
        test.raises(function() sql.table("t", {r = sql.ref("u", {on_delete = "set_null"})}) end, "null")
        test.raises(function() sql.enum({}) end, "values")
        test.raises(function() sql.table("t", {x = sql.text()}, {primary = {"y"}}) end, "y")
        test.raises(function() sql.table("t", {x = sql.text()}, {indexes = {{"y"}}}) end, "y")
        local users, posts = blog()
        test.raises(function() users:has_many("email", posts, "author_id") end, "email")
        test.raises(function() users:has_many("x", posts, "nope") end, "nope")
    end)

    test("references by name are resolved by open", function()
        local users, posts = blog()
        test.raises(function() sql.open("sqlite::memory:", {schema = {posts}}) end, "users")
        local db = assert(sql.open("sqlite::memory:", {schema = {users, posts}}))
        test.ok(db:ddl(posts)[1]:find('REFERENCES "users" ("id")', 1, true))
        test.raises(function() db:ddl(sql.table("other", {id = sql.id()})) end, "schema")
    end)

    test("plain: NULL unless null = false, no STRICT", function()
        local t = sql.table("t", {id = sql.id(), x = sql.text()}, {nulls = "implicit", strict = false})
        local db = assert(sql.open("sqlite::memory:", {schema = {t}}))
        test.eq(db:ddl(t), {'CREATE TABLE "t" ("id" INTEGER PRIMARY KEY, "x" TEXT)'})
    end)
end)
