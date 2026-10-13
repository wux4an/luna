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
