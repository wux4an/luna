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
            .. 'PRIMARY KEY ("post_id", "name"), CONSTRAINT "tags_check_short" CHECK (length(name) < 20))',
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

test.describe("queries", function()
    local users = sql.table("users", {
        id = sql.id(), email = sql.text(), name = sql.text(), age = sql.integer{null = true},
        role = sql.text(), created_at = sql.time{default = sql.now}, deleted_at = sql.time{null = true},
        password_hash = sql.text{hidden = true, null = true},
    })
    local COLS = '"id", "age", "created_at", "deleted_at", "email", "name", "role"'

    local function compiled(q) return {q:sql()} end

    test("every column but hidden ones; where with each operator", function()
        test.eq(compiled(users:where{role = "writer", ["age >="] = 18}:order("-created_at"):limit(20)), {
            'SELECT ' .. COLS .. ' FROM "users" WHERE "age" >= ? AND "role" = ? ORDER BY "created_at" DESC LIMIT 20',
            {18, "writer"}})
        local cases = {
            {{["role !="] = "admin"}, '"role" <> ?', {"admin"}},
            {{["role <>"] = "admin"}, '"role" <> ?', {"admin"}},
            {{["age >"] = 1}, '"age" > ?', {1}},
            {{["age <"] = 1}, '"age" < ?', {1}},
            {{["age <="] = 1}, '"age" <= ?', {1}},
            {{["name like"] = "An%"}, [["name" LIKE ? ESCAPE '\']], {"An%"}},
            {{["name not like"] = "An%"}, [["name" NOT LIKE ? ESCAPE '\']], {"An%"}},
            {{["name contains"] = "50%_x"}, [["name" LIKE ? ESCAPE '\']], {"%50\\%\\_x%"}},
            {{["name starts with"] = "a\\b"}, [["name" LIKE ? ESCAPE '\']], {"a\\\\b%"}},
            {{["name ends with"] = "z"}, [["name" LIKE ? ESCAPE '\']], {"%z"}},
            {{["id in"] = {1, 2, 3}}, '"id" IN (?, ?, ?)', {1, 2, 3}},
            {{["id not in"] = {4}}, '"id" NOT IN (?)', {4}},
            {{["id in"] = {}}, '1 = 0', {}},
            {{["id not in"] = {}}, '1 = 1', {}},
            {{["age between"] = {18, 65}}, '"age" BETWEEN ? AND ?', {18, 65}},
            {{deleted_at = sql.null}, '"deleted_at" IS NULL', {}},
            {{["deleted_at !="] = sql.null}, '"deleted_at" IS NOT NULL', {}},
        }
        for _, c in ipairs(cases) do
            test.eq(compiled(users:where(c[1])), {'SELECT ' .. COLS .. ' FROM "users" WHERE ' .. c[2], c[3]}, c[2])
        end
    end)

    test("or_where, fragments, select, order, offset, group, having", function()
        test.eq(compiled(users:where{role = "admin"}:or_where{["age >="] = 65}), {
            'SELECT ' .. COLS .. ' FROM "users" WHERE ("role" = ?) OR ("age" >= ?)', {"admin", 65}})
        test.eq(compiled(users:where("lower(email) = lower(?)", "A@X"):where{role = "x"}), {
            'SELECT ' .. COLS .. ' FROM "users" WHERE lower(email) = lower(?) AND "role" = ?', {"A@X", "x"}})
        test.eq(compiled(users:select("id", "email"):order({"name", "-age"}):limit(20):offset(40)), {
            'SELECT "id", "email" FROM "users" ORDER BY "name", "age" DESC LIMIT 20 OFFSET 40', {}})
        test.eq(compiled(users:offset(5)), {'SELECT ' .. COLS .. ' FROM "users" LIMIT -1 OFFSET 5', {}})
        test.eq(compiled(users:select("role", sql.raw("count(*) AS n")):group("role"):having("count(*) > ?", 5)), {
            'SELECT "role", count(*) AS n FROM "users" GROUP BY "role" HAVING count(*) > ?', {5}})
        test.eq(compiled(users:select("password_hash")), {'SELECT "password_hash" FROM "users"', {}})
    end)

    test("queries are immutable values", function()
        local base = users:where{role = "x"}
        local a, b = base:limit(1), base:where{["age >"] = 3}
        test.eq(compiled(base), {'SELECT ' .. COLS .. ' FROM "users" WHERE "role" = ?', {"x"}})
        test.ok(compiled(a)[1]:find("LIMIT 1", 1, true))
        test.ok(not compiled(b)[1]:find("LIMIT", 1, true))
    end)

    test("what cannot be a query raises, with suggestions", function()
        test.raises(function() users:where{} end, "where{}")
        test.raises(function() users:where{emial = "x"} end, 'did you mean "email"')
        test.raises(function() users:where{["age >>"] = 1} end, "operator")
        test.raises(function() users:where{["id in"] = {1, nil, 3}} end, "hole")
        test.raises(function() users:where{["id in"] = {1, sql.null}} end, "null")
        test.raises(function() users:where{["id in"] = 3} end, "list")
        test.raises(function() users:where{["age between"] = {1}} end, "between")
        test.raises(function() users:where{["age >"] = sql.null} end, "null")
        test.raises(function() users:order("nope") end, "nope")
        test.raises(function() users:select("nope") end, "nope")
        test.raises(function() users:limit(-1) end, "limit")
        test.raises(function() users:group("nope") end, "nope")
        test.raises(function() users:where("x = ?") end, "value")
    end)

    test("hidden columns are refused in conditions and orders (unless the protection is off)", function()
        local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
        test.raises(function() users:where{["password_hash like"] = "a%"}:sql(db) end, "hidden")
        test.raises(function() users:order("password_hash"):sql(db) end, "hidden")
        local open = assert(sql.open("sqlite::memory:", {schema = {users}, protect = {hidden = false}}))
        test.ok(users:where{password_hash = "x"}:sql(open))
    end)

    test("sql.pick keeps only the keys a program allows", function()
        local input = {role = "writer", ["age >="] = "18", password_hash = "x"}
        local picked, message, code = sql.pick(input, {"role", "age >="})
        test.eq({picked, code}, {nil, "invalid"})
        test.ok(message:find("password_hash", 1, true), message)
        test.eq(sql.pick({role = "writer"}, {"role", "age >="}), {role = "writer"})
        test.eq(sql.like_escape("50%_\\"), "50\\%\\_\\\\")
    end)
end)

-- A memory database with the tables created.
local function ready(tables, opts)
    opts = opts or {}
    opts.schema = tables
    local db = assert(sql.open("sqlite::memory:", opts))
    for _, t in ipairs(tables) do
        for _, statement in ipairs(db:ddl(t)) do assert(db:sql(statement)) end
    end
    return db
end

test.describe("reading", function()
    local items = sql.table("items", {
        id = sql.id(), name = sql.text(), done = sql.boolean{default = false},
        at = sql.time{null = true}, meta = sql.json{null = true}, kind = sql.enum({"a", "b"}, {default = "a"}),
        secret = sql.text{hidden = true, null = true}, big = sql.integer{null = true},
    })

    local function fill(db)
        assert(db:sql([[INSERT INTO items (id, name, done, at, meta, kind, secret, big) VALUES
            (1, 'one', 1, '2026-10-13T14:00:00.000Z', '{"tags":["x"]}', 'a', 's1', 9007199254740993),
            (2, 'two', 0, NULL, NULL, 'b', 's2', NULL),
            (3, 'three', 0, '2026-10-14T00:00:00.500Z', '[1,2]', 'a', 's3', 5)]]))
    end

    test("all, first, find, count, exists: rows converted by column, hidden ones left out", function()
        local db = ready({items})
        fill(db)
        local rows = assert(db:all(items:order("id")))
        test.eq(#rows, 3)
        test.eq(rows[1], {id = 1, name = "one", done = true, at = "2026-10-13T14:00:00.000Z", meta = {tags = {"x"}},
                          kind = "a", big = require("@std.int64")("9007199254740993")})
        test.eq(rows[2], {id = 2, name = "two", done = false, kind = "b"})
        test.eq(rows[3].meta, {1, 2})
        test.eq(db:first(items:where{done = false}).id, 2)          -- by primary key without an order
        test.eq(db:find(items, 3).name, "three")
        test.eq(db:find(items, 99), nil)
        test.eq(db:count(items), 3)
        test.eq(db:count(items:where{done = false}:limit(1)), 2)     -- the rows, not the page
        test.eq(db:count(items:limit(1), {page = true}), 1)
        test.eq({db:exists(items:where{name = "two"}), db:exists(items:where{name = "nine"})}, {true, false})
        test.eq(assert(db:all(items:select("secret"):order("id")))[1], {secret = "s1"})
        test.raises(function() db:find(items, nil) end, "key")
    end)

    test("conditions convert their values by column", function()
        local db = ready({items})
        fill(db)
        test.eq(#assert(db:all(items:where{done = true})), 1)
        test.eq(db:first(items:where{["at >="] = "2026-10-13T20:00:00+02:00"}).id, 3)  -- 18:00Z: only row 3 after
        test.eq(#assert(db:all(items:where{["at >"] = 1791921600})), 1)              -- epoch seconds (2026-10-13T20:00Z)
        test.raises(function() db:all(items:where{done = "yes"}) end, "boolean")
        test.raises(function() db:all(items:where{kind = "z"}) end, "kind")
    end)

    test("explain gives the plan", function()
        local db = ready({items})
        test.ok(assert(db:explain(items:where{id = 1})):find("items", 1, true))
    end)

    test("reads never fail on legacy data: raw values pass", function()
        local legacy = sql.table("legacy", {id = sql.id(), flag = sql.boolean(), at = sql.time()},
                                 {strict = false})
        local db = assert(sql.open("sqlite::memory:", {schema = {legacy}}))
        assert(db:sql('CREATE TABLE "legacy" ("id" INTEGER PRIMARY KEY, "flag", "at")'))
        assert(db:sql("INSERT INTO legacy VALUES (1, 'yes', '2026-10-13 14:00:00')"))
        test.eq(db:find(legacy, 1), {id = 1, flag = "yes", at = "2026-10-13 14:00:00"})
    end)
end)

test.describe("writing", function()
    local function tables()
        local users = sql.table("users", {
            id = sql.id(),
            email = sql.text{unique = true, validate = schema.string({pattern = "^[^@]+@[^@]+$"})},
            name = sql.text(),
            age = sql.integer{null = true, check = "age >= 0"},
            role = sql.enum({"reader", "writer", "admin"}, {default = "reader"}),
            balance = sql.integer{default = 0},
            settings = sql.json{default = sql.json_object()},
            password_hash = sql.text{hidden = true, null = true},
            token = sql.uuid{default = sql.uuid_v7},
            created_at = sql.time{default = sql.now},
        }, {before_insert = function(row) if row.email then row.email = row.email:lower() end end})
        local posts = sql.table("posts", {
            id = sql.id(), author_id = sql.ref("users", {on_delete = "cascade"}), title = sql.text(),
        })
        return users, posts
    end

    test("insert returns the row as stored: defaults, hooks on a copy, hidden columns left out", function()
        local users, posts = tables()
        local db = ready({users, posts})
        local input = {email = "ANA@X.ORG", name = "Ana", password_hash = "h"}
        local ana = assert(db:insert(users, input))
        test.eq(input.email, "ANA@X.ORG")                         -- the caller's table is untouched
        test.eq({ana.id, ana.email, ana.role, ana.balance, ana.settings, ana.password_hash},
                {1, "ana@x.org", "reader", 0, {}, nil})
        test.ok(ana.token:match("^%x+%-%x+%-7"), ana.token)       -- a UUID v7
        test.ok(ana.created_at:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d%.%d%d%dZ$"), ana.created_at)
        local more = assert(db:insert(users, {{email = "b@x.org", name = "Bea"}, {email = "c@x.org", name = "Cris"}}))
        test.eq({more[1].name, more[2].name, more[1].id, more[2].id}, {"Bea", "Cris", 2, 3})
    end)

    test("update with values, increments and NULL; delete; both need a condition", function()
        local users, posts = tables()
        local db = ready({users, posts})
        assert(db:insert(users, {email = "a@x.org", name = "A", age = 30}))
        assert(db:insert(users, {email = "b@x.org", name = "B"}))
        test.eq(db:update(users:where{id = 1}, {name = "Ana", age = sql.null, ["balance +"] = 100}), 1)
        test.eq(db:update(users:where{id = 1}, {["balance -"] = 30}), 1)
        local a = db:find(users, 1)
        test.eq({a.name, a.age, a.balance}, {"Ana", nil, 70})
        test.raises(function() db:update(users, {name = "x"}) end, "all_rows")
        test.raises(function() db:delete(users) end, "all_rows")
        test.raises(function() db:update(users:where{id = 1}, {nope = 1}) end, "nope")
        test.eq(db:update(users:all_rows(), {role = "writer"}), 2)
        test.eq(db:delete(users:where{id = 2}), 1)
        test.eq(db:delete(users:all_rows()), 1)
    end)

    test("upsert: the row, inserted or updated on its unique key", function()
        local users, posts = tables()
        local db = ready({users, posts})
        local first = assert(db:upsert(users, {email = "a@x.org", name = "A"}, {on = "email"}))
        local again = assert(db:upsert(users, {email = "a@x.org", name = "A2"}, {on = "email"}))
        test.eq({first.id, again.id, again.name, db:count(users)}, {1, 1, "A2", 1})
        local only = assert(db:upsert(users, {email = "a@x.org", name = "A3", age = 5}, {on = "email", update = {"age"}}))
        test.eq({only.name, only.age}, {"A2", 5})
    end)

    test("validation: schemas, types and enums before the database sees them", function()
        local users, posts = tables()
        local db = ready({users, posts})
        local _, message, code, detail = db:insert(users, {email = "not-an-email", name = "X"})
        test.eq({code, detail}, {"invalid", "validate"})
        test.ok(message:find("users.email", 1, true), message)
        _, _, code = db:insert(users, {email = "a@x.org", name = "X", role = "boss"})
        test.eq(code, "invalid")
        _, _, code = db:insert(users, {email = "a@x.org", name = 5})
        test.eq(code, "invalid")
        test.raises(function() db:insert(users, {email = "a@x.org", name = "X", nope = 1}) end, "nope")
    end)

    test("errors explain without values; the values come apart", function()
        local users, posts = tables()
        local db = ready({users, posts})
        assert(db:insert(users, {email = "ana@x.org", name = "Ana"}))
        local _, message, code, detail, vals = db:insert(users, {email = "ana@x.org", name = "Other"})
        test.eq({message, code, detail, vals},
                {"users.email must be unique: a row with this value exists", "constraint", "unique",
                 {email = "ana@x.org"}})
        _, message, code, detail = db:insert(posts, {author_id = 999, title = "x"})
        test.eq({message, code, detail}, {"posts.author_id refers to users.id: no such row", "constraint", "foreign_key"})
        _, message, code, detail = db:insert(users, {email = "z@x.org", name = "Z", age = -3})
        test.eq({code, detail}, {"constraint", "check"})
        test.eq(message, "users.age failed users_age_check (age >= 0)")
        _, message = db:sql("INSERT INTO users (email) VALUES ('q@x.org')")
        test.ok(message:find("NOT NULL", 1, true), message)
        local raw = ready({users, posts}, {protect = {explain = false}})
        assert(raw:insert(users, {email = "ana@x.org", name = "Ana"}))
        _, message = raw:insert(users, {email = "ana@x.org", name = "Ana"})
        test.ok(message:find("UNIQUE constraint failed", 1, true), message)
    end)
end)

-- A driver over @std.sqlite that counts the queries it runs (the
-- contract, written by a program: tests cannot reach @std's internals).
local counted = {n = 0}
do
    local sqlite = require("@std.sqlite")
    local function spread(v)
        if v == nil or next(v) == nil then return end
        if v[1] ~= nil or v.n then return unpack(v, 1, v.n or table.maxn(v)) end
        return v
    end
    local Conn = {}
    Conn.__index = Conn
    function Conn:run(text, v) return self.db:run(text, spread(v)) end
    function Conn:all(text, v) counted.n = counted.n + 1 return self.db:all(text, spread(v)) end
    function Conn:exec(text) return self.db:exec(text) end
    function Conn:readonly(text) return self.db:readonly(text) end
    function Conn:transaction(fn, opts)
        return self.db:transaction(function(tx) return fn(setmetatable({db = tx}, Conn)) end, opts)
    end
    function Conn:ok() return true end
    function Conn:close() self.db:close() end
    function Conn:limit(name) return self.db:limit(name) end
    sql.use(sql.driver({
        name = "counted",
        open = function(rest, opts)
            local db, m, c, d = sqlite.open(rest, opts)
            if not db then return nil, m, c, d end
            return setmetatable({db = db}, Conn)
        end,
        dialect = {
            quote = function(name) return '"' .. name:gsub('"', '""') .. '"' end,
            placeholder = function() return "?" end,
            types = {id = "INTEGER PRIMARY KEY", integer = "INTEGER", number = "REAL", text = "TEXT",
                     boolean = "INTEGER", time = "TEXT", json = "TEXT", blob = "BLOB", uuid = "TEXT"},
            returning = true, single_writer = true, strict_suffix = " STRICT",
            convert = {blob = {write = sqlite.blob}},
            max_variables = function(conn) return conn:limit("variables") end,
        },
    }))
end

test.describe("relations", function()
    local function tables()
        local users = sql.table("users", {id = sql.id(), name = sql.text(), role = sql.text{default = "reader"}})
        local profiles = sql.table("profiles", {id = sql.id(), user_id = sql.ref("users"), bio = sql.text()})
        local posts = sql.table("posts", {
            id = sql.id(), author_id = sql.ref("users", {null = true}), title = sql.text(),
            published = sql.boolean{default = true},
        })
        local groups = sql.table("groups", {id = sql.id(), name = sql.text()})
        local members = sql.table("members", {id = sql.id(), user_id = sql.ref("users"), group_id = sql.ref("groups")})
        users:has_many("posts", posts, "author_id")
        users:has_one("profile", profiles, "user_id")
        users:has_many("groups", groups, {through = members, from = "user_id", to = "group_id"})
        posts:belongs_to("author", users, "author_id")
        return users, profiles, posts, groups, members
    end

    local function seeded()
        local users, profiles, posts, groups, members = tables()
        local tbls = {users, profiles, posts, groups, members}
        local db = assert(sql.open("counted::memory:", {schema = tbls}))
        for _, t in ipairs(tbls) do
            for _, s in ipairs(db:ddl(t)) do assert(db:sql(s)) end
        end
        assert(db:insert(users, {{name = "ana", role = "writer"}, {name = "bea"}, {name = "cris", role = "writer"}}))
        assert(db:insert(profiles, {{user_id = 1, bio = "hi"}, {user_id = 3, bio = "yo"}}))
        assert(db:insert(posts, {{author_id = 1, title = "a1"}, {author_id = 1, title = "a2"},
                                 {author_id = 3, title = "c1", published = false}, {author_id = 1, title = "a3"},
                                 {title = "orphan"}}))
        assert(db:insert(groups, {{name = "g1"}, {name = "g2"}}))
        assert(db:insert(members, {{user_id = 1, group_id = 1}, {user_id = 1, group_id = 2}, {user_id = 3, group_id = 2}}))
        return db, users, profiles, posts, groups, members
    end

    test("with: each kind, one query per relation", function()
        local db, users, _, posts = seeded()
        counted.n = 0
        local feed = assert(db:all(posts:with("author"):order("id")))
        test.eq(counted.n, 2)
        test.eq({feed[1].author.name, feed[3].author.name, feed[5].author}, {"ana", "cris", nil})
        counted.n = 0
        local people = assert(db:all(users:with("posts", "profile", "groups"):order("id")))
        test.eq(counted.n, 4)
        local titles = {}
        for i, p in ipairs(people[1].posts) do titles[i] = p.title end
        test.eq(titles, {"a1", "a2", "a3"})
        test.eq({#people[2].posts, people[2].profile, people[1].profile.bio, #people[3].groups},
                {0, nil, "hi", 1})
        local names = {}
        for i, g in ipairs(people[1].groups) do names[i] = g.name end
        test.eq(names, {"g1", "g2"})
        test.eq(people[1].groups[1].__sql_from, nil)                 -- the carried key is stripped
    end)

    test("with conditions, orders, per-parent limits, nested", function()
        local db, users, _, posts = seeded()
        local people = assert(db:all(users:with{posts = posts:where{published = true}:order("-id"):limit(2)}:order("id")))
        local titles = {}
        for i, p in ipairs(people[1].posts) do titles[i] = p.title end
        test.eq({titles, #people[3].posts}, {{"a3", "a2"}, 0})
        local nested = assert(db:find(posts:with{author = users:with("profile")}, 3))
        test.eq(nested.author.profile.bio, "yo")
        local picked = assert(db:all(users:select("name"):with("posts"):order("id")))
        test.eq({picked[1].name, #picked[1].posts}, {"ana", 3})        -- the key it needs is added
    end)

    test("batches past the variable limit", function()
        local users = sql.table("users", {id = sql.id(), name = sql.text()})
        local posts = sql.table("posts", {id = sql.id(), author_id = sql.ref("users"), title = sql.text()})
        users:has_many("posts", posts, "author_id")
        local db = assert(sql.open("counted::memory:", {schema = {users, posts}, driver = {untrusted = true}}))
        for _, t in ipairs({users, posts}) do for _, s in ipairs(db:ddl(t)) do assert(db:sql(s)) end end
        local rows = {}
        for i = 1, 2500 do rows[i] = {name = "u" .. i} end
        assert(db:insert(users, rows))
        assert(db:insert(posts, {{author_id = 2500, title = "last"}}))
        counted.n = 0
        local all = assert(db:all(users:with("posts")))
        test.eq({#all, #all[2500].posts, counted.n}, {2500, 1, 4})   -- 1 + 3 batches of at most 1000
    end)

    test("join filters without repeating rows; left_join keeps rows without a match", function()
        local db, users, _, posts = seeded()
        local writers_posts = assert(db:all(posts:join("author"):where{["author.role"] = "writer"}:order("id")))
        test.eq(#writers_posts, 4)
        local with_posts = assert(db:all(users:join("posts"):where{["posts.published"] = true}:order("id")))
        local names = {}
        for i, u in ipairs(with_posts) do names[i] = u.name end
        test.eq(names, {"ana"})                                       -- once, though ana has three
        test.eq(db:count(users:join("posts")), 2)
        local left = assert(db:all(posts:left_join("author"):where{["author.role"] = "writer"}:order("id")))
        test.eq(#left, 5)                                             -- conditions go into ON
        test.raises(function() db:all(posts:where{["author.role"] = "x"}) end, "join")
    end)
end)

test.describe("transactions and the pool", function()
    local function accounts_table()
        return sql.table("accounts", {id = sql.id(), owner = sql.text{unique = true},
                                      balance = sql.integer{check = "balance >= 0"}})
    end

    local function file_db(dir, t, opts)
        opts = opts or {}
        opts.schema = {t}
        local db = assert(sql.open("sqlite:" .. dir .. "/bank.db", opts))
        return db
    end

    local function create(db, t)
        for _, s in ipairs(db:ddl(t)) do assert(db:sql(s)) end
    end

    test("commit, rollback, tx:rollback ends fn, a failed call never committed", function()
        local accounts = accounts_table()
        local db = ready({accounts})
        assert(db:insert(accounts, {{owner = "a", balance = 100}, {owner = "b", balance = 0}}))
        assert(db:transaction(function(tx)
            local from = assert(tx:find(accounts, 1))
            tx:update(accounts:where{id = 1}, {balance = from.balance - 30})
            tx:update(accounts:where{id = 2}, {["balance +"] = 30})
        end))
        test.eq({db:find(accounts, 1).balance, db:find(accounts, 2).balance}, {70, 30})
        local after = false
        local ok, message = db:transaction(function(tx)
            tx:update(accounts:where{id = 1}, {balance = 0})
            tx:rollback("not enough money")
            after = true
        end)
        test.eq({ok, message, after, db:find(accounts, 1).balance}, {nil, "not enough money", false, 70})
        local _, m2, code, detail = db:transaction(function(tx)
            tx:update(accounts:where{id = 2}, {["balance +"] = 500})
            tx:update(accounts:where{id = 1}, {balance = -1})          -- CHECK fails: raises out
        end)
        test.eq({code, detail, db:find(accounts, 2).balance}, {"constraint", "check", 30})
        test.ok(m2:find("accounts.balance", 1, true), m2)
        local ok3, _, code3 = db:transaction(function(tx)
            tx:update(accounts:where{id = 2}, {["balance +"] = 500})
            pcall(tx.update, tx, accounts:where{id = 1}, {balance = -1})   -- caught: still no commit
        end)
        test.eq({ok3, code3, db:find(accounts, 2).balance}, {nil, "constraint", 30})
    end)

    test("nested transactions are savepoints; db inside a transaction raises", function()
        local accounts = accounts_table()
        local db = ready({accounts})
        assert(db:insert(accounts, {owner = "a", balance = 1}))
        assert(db:transaction(function(tx)
            tx:update(accounts:where{id = 1}, {balance = 2})
            local called = pcall(tx.transaction, tx, function(t2)
                t2:update(accounts:where{id = 1}, {balance = 3})
                t2:rollback("inner only")
            end)
            test.eq(called, false)
            test.raises(function() db:all(accounts) end, "use tx")
        end))
        test.eq(db:find(accounts, 1).balance, 2)
    end)

    test("a read transaction refuses writes", function()
        local dir = temp_dir()
        local accounts = accounts_table()
        local db = file_db(dir, accounts)
        create(db, accounts)
        assert(db:insert(accounts, {owner = "a", balance = 1}))
        local ok, _, code = db:transaction(function(tx)
            test.eq(#tx:all(accounts), 1)
            tx:update(accounts:where{id = 1}, {balance = 5})
        end, {read = true})
        test.eq({ok, code ~= nil, db:find(accounts, 1).balance}, {nil, true, 1})
        db:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("two tasks writing at once never meet busy; reads go on meanwhile", function()
        local async = require("@std.async")
        local dir = temp_dir()
        local accounts = accounts_table()
        local db = file_db(dir, accounts, {driver = {busy_timeout = 0}})
        create(db, accounts)
        local other = file_db(dir, accounts, {driver = {busy_timeout = 0}})   -- the same file: one turn
        local order = {}
        local a = async.spawn(function()
            return db:transaction(function(tx)
                tx:insert(accounts, {owner = "a", balance = 1})
                order[#order + 1] = "a in"
                async.sleep(0.05)
                order[#order + 1] = "a out"
            end)
        end)
        local b = async.spawn(function()
            async.sleep(0.01)
            local row, message = other:insert(accounts, {owner = "b", balance = 2})
            order[#order + 1] = "b"
            return row, message
        end)
        local c = async.spawn(function()
            async.sleep(0.02)
            local seen = db:count(accounts)                           -- a reader: a's row is not committed
            order[#order + 1] = "c " .. seen
            return seen
        end)
        test.eq(a:wait(), true)
        test.ok(b:wait())
        test.eq(c:wait(), 0)
        test.eq(order, {"a in", "c 0", "a out", "b"})
        test.eq(db:count(accounts), 2)
        db:close()
        other:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("a memory database is one connection: reads wait for the turn", function()
        local async = require("@std.async")
        local accounts = accounts_table()
        local db = ready({accounts})
        local a = async.spawn(function()
            return db:transaction(function(tx)
                tx:insert(accounts, {owner = "a", balance = 1})
                async.sleep(0.03)
            end)
        end)
        local c = async.spawn(function()
            async.sleep(0.01)
            return db:count(accounts)
        end)
        test.eq({a:wait(), c:wait()}, {true, 1})
    end)

    test("a cancelled task gives its turn back", function()
        local async = require("@std.async")
        local accounts = accounts_table()
        local db = ready({accounts})
        local a = async.spawn(function()
            db:transaction(function(tx)
                tx:insert(accounts, {owner = "a", balance = 1})
                async.sleep(10)
            end)
        end)
        async.sleep(0.01)
        a:cancel()
        pcall(a.wait, a)
        assert(db:insert(accounts, {owner = "b", balance = 1}))
        test.eq(db:count(accounts), 1)                                -- a's insert rolled back
    end)
end)

test.describe("migrations", function()
    local embed = require("@std.embed")
    local files = embed.files("sql_data/migrations/*.lua")
    local DIR = "sql_data/migrations"
    local env = {seed_emails = function() return {"a@seed", "b@seed"} end}

    local function applied(db)
        local names = {}
        for i, r in ipairs(assert(db:sql_read("SELECT name FROM schema_migrations ORDER BY name"))) do names[i] = r.name end
        return names
    end

    test("up in number order, once; down and to", function()
        local db = assert(sql.open("sqlite::memory:"))
        assert(db:migrate(files, {dir = DIR, env = env}))
        test.eq(applied(db), {"0001_init", "0002_add_role", "0003_seed"})
        test.eq(assert(db:sql_read("SELECT count(*) AS n FROM users")), {{n = 2}})
        assert(db:migrate(files, {dir = DIR, env = env}))               -- nothing pending
        test.eq(#applied(db), 3)
        assert(db:migrate(files, {dir = DIR, env = env, to = "0001_init"}))
        test.eq(applied(db), {"0001_init"})
        assert(db:migrate(files, {dir = DIR, env = env, to = "0002_add_role"}))
        test.eq(applied(db), {"0001_init", "0002_add_role"})
        local status = db:migrations(files, {dir = DIR})
        test.eq({status[1].applied, status[3].name, status[3].applied}, {true, "0003_seed", false})
    end)

    test("a plain table of files; a failure stops there, the earlier ones stay", function()
        local db = assert(sql.open("sqlite::memory:"))
        local plain = {
            ["0001_a.lua"] = "return {up = [[CREATE TABLE a (x)]], down = [[DROP TABLE a]]}",
            ["0002_bad.lua"] = "return {up = [[CREATE TABLE b (x); SELEC nonsense;]]}",
            ["0003_c.lua"] = "return {up = [[CREATE TABLE c (x)]]}",
        }
        local ok, message, code = db:migrate(plain)
        test.eq({ok, code}, {nil, "invalid"})
        test.ok(message:find("0002_bad", 1, true), message)
        test.eq(applied(db), {"0001_a"})
        test.eq(#assert(db:sql_read("SELECT name FROM sqlite_schema WHERE name = 'b'")), 0)
        local _, _, c2 = db:migrate(plain, {to = "0001_a"})
        test.eq(c2, nil)
        local _, m3, c3 = db:migrate({["0001_a.lua"] = "return {up = [[CREATE TABLE a (x)]]}"}, {to = "0000"})
        test.eq(c3, "invalid", m3)
    end)

    test("refusals: a changed applied file, a missing one, a gap; status reports them", function()
        local db = assert(sql.open("sqlite::memory:"))
        local one = "return {up = [[CREATE TABLE a (x)]], down = [[DROP TABLE a]]}"
        local three = "return {up = [[CREATE TABLE c (x)]], down = [[DROP TABLE c]]}"
        assert(db:migrate({["0001_a.lua"] = one, ["0003_c.lua"] = three}))
        local _, m1, c1 = db:migrate({["0001_a.lua"] = one .. " -- edited", ["0003_c.lua"] = three})
        test.eq(c1, "invalid")
        test.ok(m1:find("0001_a", 1, true) and m1:find("changed", 1, true), m1)
        local _, m2, c2 = db:migrate({["0003_c.lua"] = three})
        test.eq(c2, "invalid")
        test.ok(m2:find("0001_a", 1, true), m2)
        local _, m3, c3 = db:migrate({["0001_a.lua"] = one, ["0002_b.lua"] = one:gsub(" a ", " b "), ["0003_c.lua"] = three})
        test.eq(c3, "invalid")
        test.ok(m3:find("0002_b", 1, true), m3)
        assert(db:migrate({["0001_a.lua"] = one, ["0002_b.lua"] = "return {up = [[CREATE TABLE b (x)]]}",
                          ["0003_c.lua"] = three}, {allow_gaps = true}))
        local status = db:migrations({["0001_a.lua"] = one .. "--x", ["0002_b.lua"] = "return {up = [[CREATE TABLE b (x)]]}"})
        test.eq({status[1].problem ~= nil, status[3].name, status[3].problem ~= nil}, {true, "0003_c", true})
        test.raises(function() db:migrate({["init.lua"] = one}) end, "NNNN")
    end)

    test("foreign keys off for a rebuild, checked before they come back", function()
        local db = assert(sql.open("sqlite::memory:"))
        assert(db:migrate(files, {dir = DIR, env = env, to = "0002_add_role"}))
        assert(db:sql("INSERT INTO users (email) VALUES ('x@y')"))
        assert(db:sql("INSERT INTO posts (author_id, title) VALUES (1, 't')"))
        local rebuild = [[return {foreign_keys = false, up = [=[
            CREATE TABLE users_new (id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE, role TEXT NOT NULL) STRICT;
            INSERT INTO users_new SELECT id, email, role FROM users;
            DROP TABLE users;
            ALTER TABLE users_new RENAME TO users;
        ]=]}]]
        local plain = {}
        for _, n in ipairs({"0001_init.lua", "0002_add_role.lua"}) do plain[n] = assert(files:read(DIR .. "/" .. n)) end
        plain["0003_rebuild.lua"] = rebuild
        assert(db:migrate(plain))
        test.eq(assert(db:sql_read("SELECT count(*) AS n FROM posts")), {{n = 1}})
        test.eq(assert(db:sql_read("PRAGMA foreign_keys")), {{foreign_keys = 1}})
        plain["0004_orphan.lua"] = [[return {foreign_keys = false, up = "DELETE FROM users"}]]
        local _, message, code = db:migrate(plain)
        test.eq(code, "constraint")
        test.ok(message:find("0004_orphan", 1, true), message)
        test.eq(assert(db:sql_read("SELECT count(*) AS n FROM users")), {{n = 1}})
    end)

    test("two processes: the second waits for the lock and finds the work done", function()
        local process = require("@std.process")
        local env_mod = require("@std.env")
        local LUNA = os.getenv("LUNA") or assert(env_mod.executable())
        local dir = temp_dir()
        local path = dir .. "/m.db"
        local script = dir .. "/child.lua"
        assert(fs.write(script, ([[
            local sql = require("@std.sql")
            local db = assert(sql.open("sqlite:%s"))
            assert(db:migrate({
                ["0001_slow.lua"] = "return {up = function(tx) require_sleep(0.5) tx:sql('CREATE TABLE s (x)') end}",
            }, {env = {require_sleep = require("@std.time").sleep}}))
            print("child done")
        ]]):format(path)))
        local child = assert(process.spawn({LUNA, "run", script}, {stdout = "pipe"}))
        require("@std.time").sleep(0.2)
        local db = assert(sql.open("sqlite:" .. path))
        assert(db:migrate({
            ["0001_slow.lua"] = "return {up = function(tx) require_sleep(0.5) tx:sql('CREATE TABLE s (x)') end}",
        }, {env = {require_sleep = function() end}}))
        local out = ""
        while true do
            local piece = child:read(4096)
            if not piece then break end
            out = out .. piece
        end
        local result = child:wait()
        test.eq({result.code, out:find("child done", 1, true) ~= nil}, {0, true})
        test.eq(assert(db:sql_read("SELECT count(*) AS n FROM schema_migrations")), {{n = 1}})
        db:close()
        assert(fs.remove(dir, {recursive = true}))
    end)
end)

-- What an adversarial review of the code found (each test failed before its fix).
test.describe("review", function()
    local function blogdb()
        local users = sql.table("users", {id = sql.id(), name = sql.text(), role = sql.text{default = "reader"}})
        local posts = sql.table("posts", {id = sql.id(), author_id = sql.ref("users", {null = true}), title = sql.text()})
        users:has_many("posts", posts, "author_id")
        users:has_one("first_post", posts, "author_id")
        posts:belongs_to("author", users, "author_id")
        local db = ready({users, posts})
        assert(db:insert(users, {{name = "ana", role = "writer"}, {name = "bea"}}))
        assert(db:insert(posts, {{author_id = 1, title = "a1"}, {author_id = 1, title = "a2"}, {author_id = 2, title = "b1"}}))
        return db, users, posts
    end

    test("update and delete keep joins, limits and orders (through the key)", function()
        local db, users, posts = blogdb()
        test.eq(db:delete(posts:join("author"):where{["author.role"] = "writer"}), 2)
        test.eq(db:count(posts), 1)
        db, users, posts = blogdb()
        test.eq(db:delete(posts:where{["id >"] = 0}:order("-id"):limit(1)), 1)
        test.eq(db:find(posts, 3), nil)
        test.eq(db:update(users:join("posts"):where{["posts.title"] = "a1"}, {name = "X"}), 1)
        test.eq(db:find(users, 2).name, "bea")
    end)

    test("sql_read refuses what changes the connection", function()
        local db = blogdb()
        for _, text in ipairs({"BEGIN", "COMMIT", "ROLLBACK", "SAVEPOINT x", "PRAGMA query_only = 0",
                               "PRAGMA query_only(0)", "PRAGMA foreign_keys = OFF"}) do
            test.raises(function() db:sql_read(text) end, "sql_read")
        end
        test.ok(db:sql_read("PRAGMA table_info(users)"))
    end)

    test("read transactions cannot write, also on one connection", function()
        local db, users = blogdb()
        local ok = db:transaction(function(tx) tx:insert(users, {name = "c"}) end, {read = true})
        test.eq({ok, db:count(users)}, {nil, 2})
        test.ok(db:insert(users, {name = "d"}))                       -- the connection writes again after
    end)

    test("two dbs of one file in one task: an error, never busy", function()
        local dir = temp_dir()
        local t = sql.table("t", {id = sql.id(), x = sql.text()})
        local a = assert(sql.open("sqlite:" .. dir .. "/x.db", {schema = {t}}))
        for _, s in ipairs(a:ddl(t)) do assert(a:sql(s)) end
        local b = assert(sql.open("sqlite:" .. dir .. "/x.db", {schema = {t}}))
        local started = os.clock()
        test.raises(function()
            a:transaction(function(tx)
                tx:insert(t, {x = "1"})
                b:insert(t, {x = "2"})
            end)
        end, "another database")
        test.ok(os.clock() - started < 1)
        a:close() b:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("loading @std.async inside a transaction: db still raises 'use tx'", function()
        local db, users = blogdb()
        test.raises(function()
            db:transaction(function()
                require("@std.async")
                db:count(users)
            end)
        end, "use tx")
    end)

    test("relations: limits only where they mean something; joins never repeat rows", function()
        local db, users, posts = blogdb()
        test.raises(function() db:all(posts:with{author = users:limit(1)}) end, "belongs_to")
        test.raises(function() db:all(users:left_join("posts")) end, "left_join")
        test.eq(#assert(db:all(users:join("first_post"))), 2)          -- EXISTS: ana once
        test.eq(db:count(users:join("first_post")), 2)
        test.raises(function() db:all(users:with{posts = posts:select("author_id"):group("author_id")}) end, "group")
    end)

    test("a table check named like a column; distinct constraint names", function()
        local acc = sql.table("acc", {id = sql.id(), email = sql.text{check = "length(email) > 3"}},
                              {checks = {email = "email LIKE '%@%'"}})
        local db = ready({acc})
        local _, message, code, detail = db:insert(acc, {email = "abcdef"})
        test.eq({code, detail}, {"constraint", "check"})
        test.ok(message:find("acc_check_email", 1, true), message)
    end)

    test("foreign keys follow the protection", function()
        local t = sql.table("t", {id = sql.id()})
        for _, opts in ipairs({{plain = true}, {protect = {foreign_keys = false}}}) do
            local db = ready({t}, opts)
            test.eq(assert(db:sql_read("PRAGMA foreign_keys")), {{foreign_keys = 0}})
        end
    end)

    test("times: impossible dates, offsets, leap seconds and non-finite numbers are invalid", function()
        local t = sql.table("t", {id = sql.id(), at = sql.time()})
        local db = ready({t})
        for _, v in ipairs({"2026-02-31", "2026-10-13T10:00:00+99:99", "2026-10-13T23:59:60Z", 0 / 0, math.huge}) do
            local _, _, code, detail = db:insert(t, {at = v})
            test.eq({code, detail}, {"invalid", "validate"}, tostring(v))
        end
    end)

    test("JSON null reads back as sql.json_null", function()
        local t = sql.table("t", {id = sql.id(), j = sql.json()})
        local db = ready({t})
        test.eq(assert(db:insert(t, {j = sql.json_null})).j, sql.json_null)
    end)

    test("upsert: update columns must be given; hooks' columns count; index columns in any order", function()
        local t = sql.table("t", {id = sql.id(), a = sql.text(), b = sql.text(), name = sql.text{null = true},
                                  stamp = sql.text{null = true}},
                            {indexes = {{columns = {"a", "b"}, unique = true, where = "a IS NOT NULL"}},
                             before_insert = function(r) r.stamp = "hooked" end})
        local db = ready({t})
        assert(db:insert(t, {a = "x", b = "y", name = "keep"}))
        test.raises(function() db:upsert(t, {a = "x", b = "y"}, {on = {"b", "a"}, update = {"name"}}) end, "name")
        local row = assert(db:upsert(t, {a = "x", b = "y"}, {on = {"b", "a"}}))
        test.eq({row.name, row.stamp}, {"keep", "hooked"})
    end)

    test("increments: numeric columns only, not with the same column set", function()
        local t = sql.table("t", {id = sql.id(), name = sql.text(), n = sql.integer()})
        local db = ready({t})
        assert(db:insert(t, {name = "big", n = 1}))
        test.raises(function() db:update(t:where{id = 1}, {["name +"] = 1}) end, "name")
        test.raises(function() db:update(t:where{id = 1}, {n = 1, ["n +"] = 5}) end, "twice")
    end)

    test("insert: an empty table raises; a list inside tx keeps the values", function()
        local t = sql.table("t", {id = sql.id(), u = sql.text{unique = true}})
        local db = ready({t})
        test.raises(function() db:insert(t, {}) end, "empty")
        assert(db:insert(t, {u = "a"}))
        local _, _, code, _, vals = db:transaction(function(tx) tx:insert(t, {{u = "b"}, {u = "a"}}) end)
        test.eq({code, vals}, {"constraint", {u = "a"}})
    end)

    test("fragments: a ? in a string literal is not a value; raw select takes none", function()
        local t = sql.table("t", {id = sql.id(), x = sql.text()})
        local db = ready({t})
        assert(db:insert(t, {x = "what?"}))
        test.eq(#assert(db:all(t:where("x LIKE '%?' AND id = ?", 1))), 1)
        test.raises(function() t:select(sql.raw("? AS v")) end, "value")
    end)

    test("group refuses hidden columns", function()
        local t = sql.table("t", {id = sql.id(), secret = sql.text{hidden = true}})
        local db = ready({t})
        test.raises(function() db:all(t:select(sql.raw("count(*) AS n")):group("secret")) end, "hidden")
    end)
end)

test.describe("sync and diff", function()
    local function v1()
        local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, age = sql.integer{null = true}},
                                {indexes = {{"age"}}})
        local posts = sql.table("posts", {id = sql.id(), author_id = sql.ref("users"), title = sql.text()})
        return users, posts
    end

    local function names(db, kind)
        local out = {}
        for _, r in ipairs(assert(db:sql_read("SELECT name FROM sqlite_schema WHERE type = ? AND name NOT LIKE 'sqlite_%' ORDER BY name", {kind}))) do
            out[#out + 1] = r.name
        end
        return out
    end

    local function columns(db, t)
        local out = {}
        for _, r in ipairs(assert(db:sql_read("PRAGMA table_info(" .. t .. ")"))) do out[#out + 1] = r.name end
        table.sort(out)
        return out
    end

    test("tables and indexes created; twice is a no-op", function()
        local users, posts = v1()
        local db = assert(sql.open("sqlite::memory:", {schema = {users, posts}}))
        local report = assert(db:sync())
        test.eq(names(db, "table"), {"posts", "users"})
        test.eq(names(db, "index"), {"users_age_index"})
        test.ok(#report.applied > 0)
        test.eq(assert(db:sync()), {applied = {}, pending = {}, lost = {}})
    end)

    test("additive: a column, an index, renames; data kept", function()
        local users, posts = v1()
        local path = temp_dir() .. "/s.db"
        local db = assert(sql.open("sqlite:" .. path, {schema = {users, posts}}))
        assert(db:sync())
        assert(db:insert(users, {email = "a@x", age = 3}))
        local u2 = sql.table("users", {id = sql.id(), mail = sql.text{unique = true, renamed_from = "email"},
                                       age = sql.integer{null = true}, nick = sql.text{null = true}},
                             {indexes = {{"age"}, {"nick"}}})
        local db2 = assert(sql.open("sqlite:" .. path, {schema = {u2, posts}}))
        local report = assert(db2:sync())
        test.eq(#report.pending, 0)
        test.eq(columns(db2, "users"), {"age", "id", "mail", "nick"})
        test.eq(db2:find(u2, 1).mail, "a@x")
        test.eq(names(db2, "index"), {"users_age_index", "users_nick_index"})
        test.eq(assert(db2:sync()), {applied = {}, pending = {}, lost = {}})
    end)

    test("what loses data waits for destructive = true, then goes through the rebuild", function()
        local users, posts = v1()
        local path = temp_dir() .. "/s.db"
        local db = assert(sql.open("sqlite:" .. path, {schema = {users, posts}}))
        assert(db:sync())
        assert(db:insert(users, {{email = "a@x", age = 3}, {email = "b@x"}}))
        assert(db:insert(posts, {author_id = 1, title = "t"}))
        assert(db:sql("CREATE VIEW mails AS SELECT email FROM users WHERE id > 0"))
        assert(db:sql("CREATE TRIGGER no_empty BEFORE INSERT ON users WHEN NEW.email = '' BEGIN SELECT RAISE(ABORT, 'empty'); END"))
        -- age dropped, a NOT NULL column with a fill, email STRICT TEXT kept
        local u2 = sql.table("users", {id = sql.id(), email = sql.text{unique = true},
                                       level = sql.integer{fill = 1}}, {})
        local db2 = assert(sql.open("sqlite:" .. path, {schema = {u2, posts}}))
        local report = assert(db2:sync())
        test.eq(#report.applied, 0)
        test.ok(#report.pending > 0 and report.lost[1]:find("users.age", 1, true), report.lost[1])
        test.eq(columns(db2, "users"), {"age", "email", "id"})
        report = assert(db2:sync({destructive = true}))
        test.eq(columns(db2, "users"), {"email", "id", "level"})
        test.eq(assert(db2:sql_read("SELECT email, level FROM users ORDER BY id")),
                {{email = "a@x", level = 1}, {email = "b@x", level = 1}})
        test.eq(names(db2, "trigger"), {"no_empty"})
        test.eq(assert(db2:sql_read("SELECT email FROM mails ORDER BY email")), {{email = "a@x"}, {email = "b@x"}})
        test.eq(#assert(db2:sql_read("SELECT * FROM posts")), 1)
        test.eq(assert(db2:sql_read("PRAGMA foreign_key_check")), {})
        test.eq(assert(db2:sync({destructive = true})), {applied = {}, pending = {}, lost = {}})
    end)

    test("a view that needs a dropped column fails the rebuild, naming it; nothing changes", function()
        local users, posts = v1()
        local path = temp_dir() .. "/s.db"
        local db = assert(sql.open("sqlite:" .. path, {schema = {users, posts}}))
        assert(db:sync())
        assert(db:sql("CREATE VIEW ages AS SELECT age FROM users"))
        local u2 = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
        local db2 = assert(sql.open("sqlite:" .. path, {schema = {u2, posts}}))
        local ok, message = db2:sync({destructive = true})
        test.eq(ok, nil)
        test.ok(message:find("ages", 1, true), message)
        test.eq(columns(db2, "users"), {"age", "email", "id"})
    end)

    test("undeclared tables stay unless dropped by name; internals never", function()
        local users = sql.table("users", {id = sql.id(), email = sql.text()})
        local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
        assert(db:sql("CREATE TABLE legacy (x)"))
        assert(db:sql("CREATE TABLE gone (x)"))
        assert(db:sync())
        test.eq(names(db, "table"), {"gone", "legacy", "users"})
        assert(db:sync({destructive = true, drop = {"gone"}}))
        test.eq(names(db, "table"), {"legacy", "users"})
        test.raises(function() db:sync({drop = {"schema_migrations"}}) end, "schema_migrations")
    end)

    test("a table renamed; a type changed through using; AUTOINCREMENT's counter carried; a new check loses nothing", function()
        local users = sql.table("users", {id = sql.id{autoincrement = true}, email = sql.text{unique = true},
                                          age = sql.integer{null = true}}, {indexes = {{"age"}}})
        local path = temp_dir() .. "/s.db"
        local db = assert(sql.open("sqlite:" .. path, {schema = {users}}))
        assert(db:sync())
        assert(db:insert(users, {{email = "a", age = 5}, {email = "b", age = 7}}))
        assert(db:delete(users:where{email = "b"}))
        local people = sql.table("people", {id = sql.id{autoincrement = true}, email = sql.text{unique = true},
            age = sql.text{null = true, using = "CAST(age AS TEXT)"}},
            {renamed_from = "users", checks = {mail = "length(email) > 0"}})
        local db2 = assert(sql.open("sqlite:" .. path, {schema = {people}}))
        local report = assert(db2:sync())
        test.eq({#report.applied, report.pending, report.lost}, {2, {}, {}})
        test.ok(report.applied[1]:find("rename table users to people", 1, true), report.applied[1])
        test.eq(names(db2, "table"), {"people"})
        test.eq(names(db2, "index"), {})
        test.eq(assert(db2:sql_read("SELECT id, age FROM people")), {{id = 1, age = "5"}})
        local r = assert(db2:insert(people, {email = "c"}))
        test.eq(r.id, 3)
        local _, message = db2:insert(people, {email = ""})
        test.ok(message:find("people_check_mail", 1, true), message)
        test.eq(assert(db2:sync()), {applied = {}, pending = {}, lost = {}})
        local none, why = db2:diff("nothing")
        test.eq(none, nil)
        test.ok(why:find("matches", 1, true), why)
    end)

    test("a NOT NULL column without fill over rows fails, naming it; options are checked", function()
        local t = sql.table("t", {id = sql.id(), x = sql.text()})
        local db = assert(sql.open("sqlite::memory:", {schema = {t}}))
        assert(db:sync())
        assert(db:insert(t, {x = "a"}))
        local t2 = sql.table("t", {id = sql.id(), x = sql.text(), y = sql.integer()})
        local db2 = assert(sql.open("sqlite::memory:", {schema = {t2}}))
        assert(db2:sync())
        test.raises(function() db:sync({nope = true}) end, "nope")
        test.raises(function() db:diff("x", {destructive = true}) end, "destructive")
        test.raises(function() db:sync({drop = {"t"}}) end, "schema")
        test.raises(function() db:diff(1) end, "name")
        -- over rows: the copy fails and names the step
        local path = temp_dir() .. "/n.db"
        local a = assert(sql.open("sqlite:" .. path, {schema = {t}}))
        assert(a:sync())
        assert(a:insert(t, {x = "a"}))
        local b = assert(sql.open("sqlite:" .. path, {schema = {t2}}))
        local ok, message, code = b:sync()
        test.eq({ok, code}, {nil, "constraint"})
        test.ok(message:find("copying the rows", 1, true) and message:find("t.y", 1, true), message)
        test.eq(columns(b, "t"), {"id", "x"})
    end)

    test("review: a JSON default compares by value, not by the order its keys were written in", function()
        local t = sql.table("t", {id = sql.id(), j = sql.json{default = {a = 1, b = 2}}})
        local db = assert(sql.open("sqlite::memory:", {schema = {t}}))
        -- the table made with the same object, its keys in the other order
        local written = require("@std.json").encode({a = 1, b = 2})
        local other = written == '{"a":1,"b":2}' and '{"b":2,"a":1}' or '{"a":1,"b":2}'
        local ddl = db:ddl(t)[1]
        assert(db:sql((ddl:gsub(written:gsub("%p", "%%%0"), (other:gsub("%%", "%%%%"))))))
        local stored = assert(db:sql_read("SELECT dflt_value AS d FROM pragma_table_info('t') WHERE name = 'j'"))[1].d
        test.eq(stored, "'" .. other .. "'")
        test.eq(assert(db:sync()), {applied = {}, pending = {}, lost = {}})
    end)

    test("review: a rebuild that leaves rows without the row they refer to fails, and nothing changes", function()
        local users = sql.table("users", {id = sql.id()})
        local posts = sql.table("posts", {id = sql.id(), author_id = sql.ref("users")})
        local db = assert(sql.open("sqlite::memory:", {schema = {users, posts}}))
        assert(db:sql('CREATE TABLE "users" ("id" INTEGER PRIMARY KEY) STRICT'))
        assert(db:sql('CREATE TABLE "posts" ("id" INTEGER PRIMARY KEY, "author_id" INTEGER NOT NULL) STRICT'))
        assert(db:sql('INSERT INTO "posts" ("author_id") VALUES (7)'))
        local ok, message, code, detail = db:sync()
        test.eq({ok, code, detail}, {nil, "constraint", "foreign_key"})
        test.ok(message:find("posts", 1, true), message)
        test.eq(#assert(db:sql_read("SELECT * FROM pragma_foreign_key_list('posts')")), 0)
        test.eq(assert(db:sql_read("PRAGMA foreign_keys")), {{foreign_keys = 1}})
    end)

    test("diff writes a migration whose up makes the schema, and down undoes it", function()
        local users, posts = v1()
        local path = temp_dir() .. "/s.db"
        local db = assert(sql.open("sqlite:" .. path, {schema = {users, posts}}))
        assert(db:sync())
        assert(db:insert(users, {email = "a@x", age = 3}))
        local u2 = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, nick = sql.text{null = true}})
        local db2 = assert(sql.open("sqlite:" .. path, {schema = {u2, posts}}))
        local text = assert(db2:diff("drop_age"))
        test.ok(text:find("DESTRUCTIVE", 1, true) and text:find("users.age", 1, true), text)
        assert(db2:migrate({["0001_drop_age.lua"] = text}))
        test.eq(assert(db2:sync()), {applied = {}, pending = {}, lost = {}})
        test.eq(db2:find(u2, 1).email, "a@x")
        assert(db2:migrate({["0001_drop_age.lua"] = text}, {down = 1}))
        test.eq(columns(db2, "users"), {"age", "email", "id"})
    end)
end)

test.describe("command and logging", function()
    local cli = require("@std.cli")
    local users = sql.table("users", {id = sql.id(), email = sql.text(), password_hash = sql.text{hidden = true}})

    local function app(path, migrations, dir)
        local a = cli.app("notes", "Keep notes")
        a:add(sql.command{open = function() return sql.open("sqlite:" .. path, {schema = {users}}) end,
                          migrations = migrations, dir = dir})
        return a
    end

    test("status, up, down, new and diff", function()
        local dir = temp_dir()
        local path, mdir = dir .. "/app.db", dir .. "/migrations"
        local migrations = {
            ["0001_init.lua"] = 'return {up = [[CREATE TABLE "users" ("id" INTEGER PRIMARY KEY, '
                .. '"email" TEXT NOT NULL) STRICT]], down = [[DROP TABLE "users"]]}',
        }
        local a = app(path, migrations, mdir)
        local r = a:test({"db", "status"})
        test.eq({r.code, r.stdout}, {0, "pending  0001_init\n0 applied, 1 pending, 0 with problems\n"})
        r = a:test({"db", "diff", "x"})
        test.eq(r.code, 1)
        test.ok(r.stderr:find("apply every migration first", 1, true), r.stderr)
        r = a:test({"db", "up"})
        test.eq({r.code, r.stdout}, {0, "applied 1 migration(s)\n"})
        test.eq(a:test({"db", "up"}).stdout, "nothing to apply\n")
        r = a:test({"db", "status"})
        test.ok(r.stdout:find("^applied  0001_init  %d%d%d%d%-"), r.stdout)
        -- the schema has a column the migrations lack: diff writes it as 0002
        r = a:test({"db", "diff", "add_password"})
        test.eq({r.code, r.stdout}, {0, "wrote " .. mdir .. "/0002_add_password.lua\n"})
        local text = assert(fs.read(mdir .. "/0002_add_password.lua"))
        test.ok(text:find("password_hash", 1, true), text)
        -- new numbers past the files on disk too
        r = a:test({"db", "new", "seed"})
        test.eq({r.code, r.stdout}, {0, "wrote " .. mdir .. "/0003_seed.lua\n"})
        test.eq(a:test({"db", "new", "bad name"}).code, 1)
        -- the embedded migrations now include 0002: up, then down with --yes
        migrations["0002_add_password.lua"] = text
        a = app(path, migrations, mdir)
        test.eq(a:test({"db", "up"}).stdout, "applied 1 migration(s)\n")
        test.eq(a:test({"db", "diff", "again"}).stdout, "sql.diff: the database already matches the schema\n")
        r = a:test({"db", "down", "2", "--yes"})
        test.eq({r.code, r.stdout}, {0, "undid 2 migration(s)\n"})
        local db = assert(sql.open("sqlite:" .. path))
        test.eq(assert(db:sql_read("SELECT count(*) AS n FROM sqlite_schema WHERE name = 'users'")), {{n = 0}})
        db:close()
        -- a changed file is a problem: status says so and fails
        a:test({"db", "up"})
        migrations["0001_init.lua"] = migrations["0001_init.lua"] .. " "
        r = app(path, migrations, mdir):test({"db", "status"})
        test.eq(r.code, 1)
        test.ok(r.stdout:find("problem  0001_init: applied, and its file changed since", 1, true), r.stdout)
        test.raises(function() sql.command({open = 1, migrations = {}}) end, "open")
        test.raises(function() sql.command({open = print, migrations = {}, nope = 1}) end, "nope")
    end)

    test("log = true: each statement through @std.log, hidden values hidden, errors without values", function()
        local log = require("@std.log")
        local json = require("@std.json")
        local lines = {}
        log.configure({output = {write = function(_, line) lines[#lines + 1] = line end}, format = "json",
                       level = "info", modules = {sql = "debug"}})
        local ok, err = pcall(function()
            local db = assert(sql.open("sqlite::memory:", {schema = {users}, log = true}))
            assert(db:sync())
            assert(db:insert(users, {email = "a@x", password_hash = "secret"}))
            assert(db:all(users:where{email = "a@x"}))
            db:sql("INSERT INTO nosuch VALUES (?)", {"value"})
        end)
        log.configure({output = fs.stderr, format = "text", modules = {}})
        assert(ok, err)
        local records = {}
        for _, line in ipairs(lines) do records[#records + 1] = json.decode(line) end
        local insert, select, failed
        for _, r in ipairs(records) do
            if r.sql and r.sql:find("^INSERT INTO \"users\"") then insert = r end
            if r.sql and r.sql:find("^SELECT") and r.sql:find('"users"', 1, true) then select = r end
            if r.level == "warn" then failed = r end
        end
        test.eq({insert.msg, insert.values, insert.columns, insert.rows},
                {"statement", {"a@x", "<hidden>"}, {"users.email", "users.password_hash"}, 1})
        test.eq({select.values, select.columns, select.rows}, {{"a@x"}, {"users.email"}, 1})
        test.ok(type(select.ms) == "number")
        test.eq({failed.msg, failed.values, failed.code}, {"statement failed", nil, "invalid"})
        test.ok(failed.error:find("nosuch", 1, true), failed.error)
        for _, line in ipairs(lines) do test.ok(not line:find("secret", 1, true), line) end
        test.raises(function() sql.open("sqlite::memory:", {log = "yes"}) end, "log")
    end)
end)
