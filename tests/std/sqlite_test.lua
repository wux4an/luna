-- @std.sqlite (docs/specs/std-sqlite.md): SQLite's amalgamation behind a
-- synchronous driver: values, rows, transactions, functions, backup and
-- the untrusted mode, on temporary files and :memory:.
local sqlite = require("@std.sqlite")
local test = require("@std.test")

test.describe("build", function()
    test("SQLite 3.54.0", function()
        test.eq(sqlite.version(), "3.54.0")
    end)
end)

local fs = require("@std.fs")
local int64 = require("@std.int64")

local function temp_db()
    local dir = assert(fs.temp_dir({prefix = "sqlite-test-"}))
    return dir .. "/test.db", dir
end

local function mem()
    return assert(sqlite.open(":memory:"))
end

test.describe("values", function()
    test("both ways, as the spec's table says", function()
        local db = mem()
        local negzero = -1 / math.huge      -- (a -0.0 literal shares the constant 0 in Lua 5.1)
        assert(db:exec("CREATE TABLE v (x ANY) STRICT"))
        local cases = {
            {nil, "null", nil}, {true, "integer", 1}, {false, "integer", 0},
            {42, "integer", 42}, {-7, "integer", -7}, {2 ^ 53 - 1, "integer", 2 ^ 53 - 1},
            {-(2 ^ 53 - 1), "integer", -(2 ^ 53 - 1)}, {1.5, "real", 1.5}, {3.0, "integer", 3},
            {2 ^ 53, "real", 2 ^ 53}, {2 ^ 60, "real", 2 ^ 60}, {negzero, "real", 0},
            {"text", "text", "text"}, {"", "text", ""}, {"caf\195\169", "text", "caf\195\169"},
            {"a\0b", "blob", "a\0b"}, {"\255\254", "blob", "\255\254"},
            {sqlite.blob("abc"), "blob", "abc"}, {sqlite.null, "null", nil},
        }
        for i, c in ipairs(cases) do
            assert(db:run("INSERT INTO v VALUES (?)", c[1]))
            local row = assert(db:one("SELECT typeof(x) AS t, x FROM v WHERE rowid = ?", i))
            test.eq({row.t, row.x}, {c[2], c[3]}, "case " .. i)
        end
        local neg = assert(db:value("SELECT x FROM v WHERE rowid = 12"))
        test.eq(1 / neg < 0, true)                      -- -0.0 kept its sign as REAL
    end)

    test("integers past 2^53 are int64, exactly, both ways", function()
        local db = mem()
        local max = int64("9223372036854775807")
        test.eq(db:value("SELECT 9223372036854775807 AS x"), max)
        test.eq(db:value("SELECT -9223372036854775808 AS x"), int64("-9223372036854775808"))
        test.eq(db:value("SELECT 9007199254740992 AS x"), int64("9007199254740992"))   -- 2^53
        test.eq(db:value("SELECT 9007199254740991 AS x"), 2 ^ 53 - 1)
        test.eq(db:value("SELECT ? + 0 AS x", max), max)
        assert(db:exec("CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT)"))
        local r = assert(db:run("INSERT INTO t (id, v) VALUES (?, 'x')", int64("9007199254740993")))
        test.eq(r.last_id, int64("9007199254740993"))
        test.eq(r.changes, 1)
    end)

    test("what cannot be a value raises", function()
        local db = mem()
        for _, v in ipairs({{}, print, 0 / 0, io.stdout}) do
            test.raises(function() db:value("SELECT ?", v) end, "value")
        end
    end)

    test("a BLOB that is valid UTF-8 written back with sqlite.blob into a STRICT table", function()
        local db = mem()
        assert(db:exec("CREATE TABLE b (data BLOB) STRICT"))
        assert(db:run("INSERT INTO b VALUES (?)", sqlite.blob("plain")))
        local data = assert(db:value("SELECT data FROM b"))
        local _, _, code, detail = db:run("INSERT INTO b VALUES (?)", data)
        test.eq({code, detail}, {"constraint", "datatype"})
        assert(db:run("INSERT INTO b VALUES (?)", sqlite.blob(data)))
    end)
end)

test.describe("binding", function()
    test("positional, trailing nils counted, ?NNN gaps", function()
        local db = mem()
        test.eq(db:one("SELECT ? AS a, ? AS b", 1, nil), {a = 1})
        test.raises(function() db:one("SELECT ? AS a, ? AS b", 1) end, "values")
        test.raises(function() db:one("SELECT ? AS a", 1, 2) end, "values")
        test.eq(db:one("SELECT ?1 AS a, ?3 AS c", 1, "gap", 3), {a = 1, c = 3})
    end)

    test("named: every key used, none missing, sqlite.null for NULL", function()
        local db = mem()
        test.eq(db:one("SELECT :a AS a, @b AS b, $c AS c", {a = 1, b = 2, c = 3}), {a = 1, b = 2, c = 3})
        test.raises(function() db:one("SELECT :a AS a, :b AS b", {a = 1}) end, "b")
        test.raises(function() db:one("SELECT :a AS a", {a = 1, typo = 2}) end, "typo")
        test.eq(db:one("SELECT :a AS a, :b AS b", {a = 1, b = sqlite.null}), {a = 1})
        test.raises(function() db:prepare("SELECT ? AS a, :b AS b") end, "mix")
    end)
end)

test.describe("statements", function()
    test("exec, run, one, all, value, rows", function()
        local db = mem()
        assert(db:exec("CREATE TABLE u (id INTEGER PRIMARY KEY, name TEXT); CREATE INDEX u_name ON u (name);"))
        for _, name in ipairs({"ana", "bea", "cris"}) do assert(db:run("INSERT INTO u (name) VALUES (?)", name)) end
        local r = assert(db:run("UPDATE u SET name = upper(name) WHERE id > ?", 1))
        test.eq(r.changes, 2)
        test.eq(db:one("SELECT * FROM u WHERE id = 1"), {id = 1, name = "ana"})
        test.eq({db:one("SELECT * FROM u WHERE id = 99")}, {})
        test.eq(assert(db:all("SELECT name FROM u ORDER BY id")), {{name = "ana"}, {name = "BEA"}, {name = "CRIS"}})
        test.eq(db:value("SELECT count(*) AS n FROM u"), 3)
        local names = {}
        for row in assert(db:rows("SELECT name FROM u ORDER BY id")) do names[#names + 1] = row.name end
        test.eq(names, {"ana", "BEA", "CRIS"})
    end)

    test("exec: not atomic, the failing statement named, a script's BEGIN rolled back", function()
        local db = mem()
        local ok, message, code = db:exec("CREATE TABLE a (x); CREATE TABLE b (x); CREATE TABLE a (x);")
        test.eq({ok, code}, {nil, "invalid"})
        test.ok(message:find("statement 3", 1, true), message)
        test.eq(db:value("SELECT count(*) AS n FROM sqlite_schema"), 2)
        ok = db:exec("BEGIN; INSERT INTO a VALUES (1); SELECT nope;")
        test.eq(ok, nil)
        test.eq(db:value("SELECT count(*) AS n FROM a"), 0)
        test.eq(db:exec("SELECT ?"), nil)
    end)

    test("rows: break and close, errors before and during the loop", function()
        local db = mem()
        assert(db:exec("CREATE TABLE n (x); INSERT INTO n VALUES (1), (2), (3);"))
        local it = assert(db:rows("SELECT x FROM n"))
        for row in it do if row.x == 1 then break end end
        it:close()
        local rows, _, code = db:rows("SELECT nope FROM n")
        test.eq({rows, code}, {nil, "invalid"})
        local sql = "SELECT json(CASE WHEN x = 2 THEN '{' ELSE '1' END) AS y FROM n"
        test.raises(function() for _ in assert(db:rows(sql)) do end end, "malformed JSON")
    end)

    test("prepare: reuse, columns, arrays, duplicate names", function()
        local db = mem()
        assert(db:exec("CREATE TABLE a (id INTEGER, v TEXT); CREATE TABLE b (id INTEGER, w REAL);"))
        assert(db:exec("INSERT INTO a VALUES (1, 'x'); INSERT INTO b VALUES (1, 2.5);"))
        local st = assert(db:prepare("SELECT v FROM a WHERE id = ?"))
        test.eq({st:one(1), st:one(2), st:value(1)}, {{v = "x"}, nil, "x"})
        test.eq(st:columns(), {{name = "v", type = "TEXT"}})
        st:close()
        local _, message, code, detail = db:all("SELECT * FROM a JOIN b ON a.id = b.id")
        test.eq({code, detail}, {"invalid", "columns"})
        test.ok(message:find("id", 1, true))
        local arr = assert(db:prepare("SELECT * FROM a JOIN b ON a.id = b.id", {array = true}))
        test.eq(arr:all(), {{1, "x", 1, 2.5, n = 4}})
        test.eq(db:one("SELECT NULL AS a, 1 AS b"), {b = 1})
    end)

    test("the cache: more statements than it holds, one held by a loop", function()
        local db = assert(sqlite.open(":memory:", {cache = 2}))
        for i = 1, 10 do test.eq(db:value("SELECT " .. i .. " AS x"), i) end
        local outer = 0
        for row in assert(db:rows("SELECT 1 AS x UNION ALL SELECT 2")) do
            outer = outer + row.x
            test.eq(db:value("SELECT 1 AS x UNION ALL SELECT 2"), 1)   -- same SQL while the loop holds it
        end
        test.eq(outer, 3)
    end)
end)

test.describe("open", function()
    test("defaults: WAL, foreign keys, busy timeout, defensive, trusted_schema off", function()
        local path, dir = temp_db()
        local db = assert(sqlite.open(path))
        test.eq(db:value("PRAGMA journal_mode"), "wal")
        test.eq(db:value("PRAGMA foreign_keys"), 1)
        test.eq(db:value("PRAGMA busy_timeout"), 5000)
        test.eq(db:value("PRAGMA trusted_schema"), 0)
        test.eq(db:value("PRAGMA synchronous"), 1)
        local _, _, code = db:exec("PRAGMA writable_schema = ON; UPDATE sqlite_schema SET sql = 'x';")
        test.ok(code, "defensive mode refused writing the schema")
        assert(db:exec("CREATE TABLE p (id INTEGER PRIMARY KEY); CREATE TABLE c (p INTEGER REFERENCES p (id));"))
        local _, _, c2, detail = db:run("INSERT INTO c VALUES (9)")
        test.eq({c2, detail}, {"constraint", "foreign_key"})
        db:close()
        local ro = assert(sqlite.open(path, {readonly = true}))
        local _, _, c3 = ro:run("INSERT INTO p VALUES (1)")
        test.eq(c3, "read_only")
        ro:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("options: create, wal off, busy_timeout, synchronous", function()
        local path, dir = temp_db()
        local db, _, code = sqlite.open(path, {create = false})
        test.eq({db, code}, {nil, "not_found"})
        db = assert(sqlite.open(path, {wal = false, busy_timeout = 0.25, synchronous = "full"}))
        test.eq({db:value("PRAGMA journal_mode"), db:value("PRAGMA busy_timeout"), db:value("PRAGMA synchronous")},
                {"delete", 250, 2})
        db:close()
        test.raises(function() sqlite.open(path, {nope = 1}) end, "nope")
        local _, _, c = sqlite.open(dir .. "/missing/x.db")
        test.eq(c, "not_found")
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("busy: a second connection waits for the lock, then gives up", function()
        local path, dir = temp_db()
        local a = assert(sqlite.open(path))
        local b = assert(sqlite.open(path, {busy_timeout = 0.1}))
        assert(a:exec("CREATE TABLE t (x); BEGIN IMMEDIATE; INSERT INTO t VALUES (1);"))
        local _, _, code = b:run("INSERT INTO t VALUES (2)")
        test.eq(code, "busy")
        assert(a:exec("COMMIT"))
        assert(b:run("INSERT INTO t VALUES (2)"))
        a:close() b:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("the build: FTS5, JSON, math; no extension loading", function()
        local db = mem()
        local options = {}
        for row in assert(db:rows("PRAGMA compile_options")) do options[row.compile_options] = true end
        test.ok(options.ENABLE_FTS5 and options.ENABLE_MATH_FUNCTIONS and options.OMIT_LOAD_EXTENSION
                and options["THREADSAFE=2"], "compile options")
        test.eq(db:value("SELECT json_extract('{\"a\": [1, 2]}', '$.a[1]') AS x"), 2)
        test.eq(db:value("SELECT round(sqrt(16)) AS x"), 4)
        assert(db:exec("CREATE VIRTUAL TABLE d USING fts5(body); INSERT INTO d VALUES ('luna sqlite driver');"))
        test.eq(db:value("SELECT body FROM d WHERE d MATCH 'sqlite'"), "luna sqlite driver")
        local _, _, code = db:value("SELECT load_extension('x') AS x")
        test.eq(code, "invalid")
    end)

    test("errors: codes and details", function()
        local db = mem()
        assert(db:exec([[CREATE TABLE e (id INTEGER PRIMARY KEY, u TEXT UNIQUE, n TEXT NOT NULL,
                                       c INTEGER CHECK (c > 0), i INTEGER) STRICT]]))
        assert(db:run("INSERT INTO e (id, u, n, c) VALUES (1, 'a', 'x', 1)"))
        local function detail(sql) local _, _, code, d = db:run(sql) return code .. ":" .. tostring(d) end
        test.eq(detail("INSERT INTO e (u, n, c) VALUES ('a', 'x', 1)"), "constraint:unique")
        test.eq(detail("INSERT INTO e (id, n, c) VALUES (1, 'x', 1)"), "constraint:primary_key")
        test.eq(detail("INSERT INTO e (c) VALUES (1)"), "constraint:not_null")
        test.eq(detail("INSERT INTO e (n, c) VALUES ('x', 0)"), "constraint:check")
        test.eq(detail("INSERT INTO e (n, c, i) VALUES ('x', 1, 'word')"), "constraint:datatype")
        test.eq(detail("SELEC 1"), "invalid:sql")
        test.eq(detail("SELECT * FROM nope"), "invalid:sql")
        local _, message = db:run("SELEC 1")
        test.ok(message:find("^sqlite%.run: "), message)
        local path, dir = temp_db()
        assert(fs.write(path, ("not a database "):rep(100)))
        local bad, _, code, d = sqlite.open(path)
        if bad then _, _, code, d = bad:value("SELECT count(*) AS n FROM sqlite_schema") end
        test.eq({code, d}, {"invalid", "corrupt"})
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("close: twice is fine; then calls raise", function()
        local db = mem()
        local st = assert(db:prepare("SELECT 1 AS x"))
        db:close()
        db:close()
        test.raises(function() db:value("SELECT 1 AS x") end, "closed")
        test.raises(function() st:one() end, "closed")
    end)
end)

local function accounts()
    local db = mem()
    assert(db:exec([[CREATE TABLE a (id INTEGER PRIMARY KEY, balance INTEGER NOT NULL CHECK (balance >= 0));
                    INSERT INTO a VALUES (1, 100), (2, 0);]]))
    return db
end

local function balances(db)
    return {db:value("SELECT balance FROM a WHERE id = 1"), db:value("SELECT balance FROM a WHERE id = 2")}
end

test.describe("transactions", function()
    test("commit: fn's values, or true", function()
        local db = accounts()
        local ok = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = balance - 30 WHERE id = 1")
            tx:run("UPDATE a SET balance = balance + 30 WHERE id = 2")
        end)
        test.eq({ok, balances(db), db.conn:autocommit()}, {true, {70, 30}, true})
        test.eq({db:transaction(function() return "x", 2 end)}, {"x", 2})
    end)

    test("a failed call inside is never committed, even when fn ignores it", function()
        local db = accounts()
        local ok, message, code, detail = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = balance + 500 WHERE id = 2")
            tx:run("UPDATE a SET balance = balance - 500 WHERE id = 1")     -- CHECK fails: raises inside
            return true
        end)
        test.eq({ok, code, detail, balances(db)}, {nil, "constraint", "check", {100, 0}})
        test.ok(message:find("CHECK", 1, true), message)
    end)

    test("fn raising: rollback, the error goes on; fn returning nil, err: rollback, returned", function()
        local db = accounts()
        test.raises(function()
            db:transaction(function(tx)
                tx:run("UPDATE a SET balance = 0 WHERE id = 1")
                error("boom")
            end)
        end, "boom")
        test.eq({balances(db), db.conn:autocommit()}, {{100, 0}, true})
        local a, b = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = 0 WHERE id = 1")
            return nil, "not enough money"
        end)
        test.eq({a, b, balances(db)}, {nil, "not enough money", {100, 0}})
    end)

    test("a COMMIT that fails (a deferred foreign key) rolls back: never left open", function()
        local db = mem()
        assert(db:exec([[CREATE TABLE p (id INTEGER PRIMARY KEY);
                        CREATE TABLE c (p INTEGER REFERENCES p (id) DEFERRABLE INITIALLY DEFERRED);]]))
        local ok, _, code, detail = db:transaction(function(tx) tx:run("INSERT INTO c VALUES (9)") end)
        test.eq({ok, code, detail, db.conn:autocommit()}, {nil, "constraint", "foreign_key", true})
        test.eq(db:value("SELECT count(*) AS n FROM c"), 0)
    end)

    test("nested calls are savepoints", function()
        local db = accounts()
        local ok = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = 90 WHERE id = 1")
            local called = pcall(tx.transaction, tx, function(t2)   -- a failed savepoint raises, like any tx call
                t2:run("UPDATE a SET balance = 80 WHERE id = 1")
                t2:run("UPDATE a SET balance = -1 WHERE id = 1")             -- fails: only the inner part goes
            end)
            test.eq(called, false)
            tx:transaction(function(t2) t2:run("UPDATE a SET balance = 5 WHERE id = 2") end)
        end)
        test.eq({ok, balances(db)}, {true, {90, 5}})
    end)

    test("when SQLite rolls the whole transaction back, nothing is rolled back twice", function()
        local db = accounts()
        assert(db:exec([[CREATE TRIGGER stop BEFORE UPDATE ON a WHEN NEW.balance = 7
                        BEGIN SELECT RAISE(ROLLBACK, 'stopped'); END;]]))
        local ok, message, code = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = 50 WHERE id = 1")
            local called, err = pcall(tx.transaction, tx, function(t2) t2:run("UPDATE a SET balance = 7 WHERE id = 2") end)
            test.eq(called, false)
            test.ok(tostring(err[1]):find("stopped", 1, true), tostring(err[1]))
        end)
        test.eq({ok, code, balances(db), db.conn:autocommit()}, {nil, "constraint", {100, 0}, true})
        test.ok(message:find("stopped", 1, true), message)
    end)

    test("modes; a COMMIT by hand inside raises", function()
        local db = accounts()
        for _, mode in ipairs({"deferred", "immediate", "exclusive"}) do
            assert(db:transaction(function(tx) tx:run("UPDATE a SET balance = 1 WHERE id = 2") end, {mode = mode}))
        end
        test.raises(function() db:transaction(function() end, {mode = "eventually"}) end, "mode")
        test.raises(function() db:transaction(function(tx) tx:exec("COMMIT") end) end, "ended")
        test.eq(db.conn:autocommit(), true)
    end)

    test("another task's call during a transaction raises", function()
        local async = require("@std.async")
        local db = accounts()
        local other
        local ok = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = 1 WHERE id = 1")
            other = async.spawn(function()
                return pcall(db.run, db, "UPDATE a SET balance = 2 WHERE id = 2")
            end)
            async.sleep(0.01)
        end)
        local called, err = other:wait()
        test.eq({ok, called}, {true, false})
        test.ok(tostring(err):find("another task", 1, true), tostring(err))
        test.eq(balances(db), {1, 0})
    end)
end)

test.describe("functions", function()
    test("a scalar function: values both ways, deterministic", function()
        local db = mem()
        assert(db:func("slug", function(s) return (s:lower():gsub("%W+", "-")) end, {deterministic = true}))
        assert(db:func("pair", function(a, b) return a + b end, {args = 2}))
        assert(db:func("none", function() return nil end))
        test.eq(db:value("SELECT slug('Hola Mundo!') AS x"), "hola-mundo-")
        test.eq(db:value("SELECT pair(2, 3) AS x"), 5)
        test.eq(db:value("SELECT none() IS NULL AS x"), 1)
        local _, _, code = db:value("SELECT pair(1) AS x")
        test.eq(code, "invalid")
    end)

    test("an error raised inside is the statement's; a yield too; close inside raises", function()
        local db = mem()
        assert(db:func("boom", function() error("kaboom") end))
        local _, message, code, detail = db:value("SELECT boom() AS x")
        test.eq({code, detail}, {"invalid", "sql"})
        test.ok(message:find("kaboom", 1, true), message)
        assert(db:func("closer", function() db:close() end))
        local _, m2 = db:value("SELECT closer() AS x")
        test.ok(m2:find("inside", 1, true), m2)
        test.eq(db:value("SELECT 1 AS x"), 1)                       -- still open
        local async = require("@std.async")
        assert(db:func("waits", function() async.sleep(0.001) return 1 end))
        local task = async.spawn(function() return db:value("SELECT waits() AS x") end)
        local value, m3, c3 = task:wait()
        test.eq({value, c3}, {nil, "invalid"}, tostring(m3))
    end)

    test("a function in the program's SQL only, unless innocuous", function()
        local db = mem()
        assert(db:func("direct", function(x) return x end, {deterministic = true}))
        assert(db:func("safe", function(x) return x end, {deterministic = true, innocuous = true}))
        assert(db:exec("CREATE TABLE t (x TEXT)"))
        local _, _, code = db:exec("CREATE INDEX t_direct ON t (direct(x)); INSERT INTO t VALUES ('a');")
        test.eq(code, "invalid")
        assert(db:exec("CREATE INDEX t_safe ON t (safe(x)); INSERT INTO t VALUES ('a');"))
        assert(db:exec("CREATE VIEW v AS SELECT direct(x) AS y FROM t"))
        local _, _, c2 = db:all("SELECT * FROM v")
        test.eq(c2, "invalid")
    end)

    test("a function that refers to its own connection does not keep it alive", function()
        local alive = setmetatable({}, {__mode = "v"})
        do
            local db = mem()
            assert(db:func("again", function() return db:value("SELECT 1 AS x") end))
            alive[1] = db
        end
        collectgarbage()
        collectgarbage()
        test.eq(alive[1], nil)
    end)
end)

test.describe("backup and closing", function()
    test("backup: a consistent copy that opens, without leftovers", function()
        local path, dir = temp_db()
        local db = assert(sqlite.open(path))
        assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (1), (2), (3);"))
        assert(db:backup(dir .. "/copy.db"))
        local copy = assert(sqlite.open(dir .. "/copy.db", {readonly = true}))
        test.eq(copy:value("SELECT sum(x) AS s FROM t"), 6)
        copy:close()
        test.eq(fs.list(dir), {"copy.db", "test.db", "test.db-shm", "test.db-wal"})
        assert(fs.write(dir .. "/stale.db-wal", "old"))
        local ok, _, code = db:backup(dir .. "/stale.db")
        test.eq({ok, code, fs.exists(dir .. "/stale.db")}, {nil, "exists", false})
        test.raises(function() db:transaction(function() db:backup(dir .. "/in.db") end) end, "transaction")
        db:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("close during a loop, a transaction; statements and loops after close", function()
        local db = mem()
        assert(db:exec("CREATE TABLE n (x); INSERT INTO n VALUES (1), (2);"))
        local it = assert(db:rows("SELECT x FROM n"))
        it()
        local st = assert(db:prepare("SELECT x FROM n"))
        test.raises(function() db:transaction(function() db:close() end) end, "transaction")
        db:close()
        test.raises(function() it() end, "closed")
        test.raises(function() st:all() end, "closed")
        test.raises(function() db:run("SELECT 1") end, "closed")
    end)

    test("a thread opens its own connection to the same file", function()
        local async = require("@std.async")
        local path, dir = temp_db()
        local db = assert(sqlite.open(path))
        assert(db:exec("CREATE TABLE t (x INTEGER)"))
        local task = assert(async.thread(function(p)
            local s = require("@std.sqlite")
            local own = assert(s.open(p))
            for i = 1, 100 do assert(own:run("INSERT INTO t VALUES (?)", i)) end
            return own:value("SELECT count(*) AS n FROM t")
        end, path))
        test.eq(task:wait(), 100)
        test.eq(db:value("SELECT sum(x) AS s FROM t"), 5050)
        db:close()
        assert(fs.remove(dir, {recursive = true}))
    end)
end)

local RUNAWAY = "WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c) SELECT count(*) AS n FROM c"

test.describe("untrusted and timeout", function()
    test("timeout stops a runaway statement", function()
        local db = assert(sqlite.open(":memory:", {timeout = 0.2}))
        local started = os.clock()
        local _, _, code = db:value(RUNAWAY)
        test.eq(code, "timeout")
        test.ok(os.clock() - started < 2, "stopped in time")
        test.eq(db:value("SELECT 1 AS x"), 1)                       -- the connection goes on
    end)

    test("untrusted: a runaway statement stops by default", function()
        local db = assert(sqlite.open(":memory:", {untrusted = true, timeout = 0.2}))
        local _, _, code = db:value(RUNAWAY)
        test.eq(code, "timeout")
    end)

    test("untrusted: no files made, no settings changed, no huge values", function()
        local path, dir = temp_db()
        local db = assert(sqlite.open(path, {untrusted = true}))
        assert(db:exec("CREATE TABLE t (x)"))
        local _, _, c1 = db:exec("ATTACH '" .. dir .. "/other.db' AS o")
        local _, _, c2 = db:exec("VACUUM INTO '" .. dir .. "/copy.db'")
        local _, _, c3 = db:exec("  /* hidden */ vacuum")
        local _, _, c4 = db:exec("PRAGMA foreign_keys = OFF")
        test.ok(c1 and c2 and c3 and c4, "refused")
        test.eq(fs.list(dir), {"test.db", "test.db-shm", "test.db-wal"})
        test.eq(db:value("PRAGMA foreign_keys"), 1)                  -- reading is fine
        local _, _, c5 = db:value("SELECT length(zeroblob(1000000000)) AS n")
        test.eq(c5, "too_long")
        local _, _, c6 = db:value("SELECT " .. ("1 + "):rep(50) .. "1 AS x")
        test.eq(c6, "invalid")                                     -- expression depth
        assert(db:backup(dir .. "/mine.db"))                       -- the program's own backup still works
        db:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("untrusted: a damaged file is refused at open", function()
        local path, dir = temp_db()
        local db = assert(sqlite.open(path))
        assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (randomblob(3000)), (randomblob(3000));"))
        db:close()
        local data = assert(fs.read(path))
        -- damage the second page's header (its b-tree page type)
        assert(fs.write(path, data:sub(1, 4096) .. "\255" .. data:sub(4096 + 2)))
        local bad, _, code, detail = sqlite.open(path, {untrusted = true, wal = false})
        test.eq({bad, code, detail}, {nil, "invalid", "corrupt"})
        assert(fs.remove(dir, {recursive = true}))
    end)
end)

-- What an adversarial review of the code found (each test failed before its fix).
test.describe("review", function()
    test("a transaction inside a task or a coroutine is its own", function()
        local async = require("@std.async")
        local db = accounts()
        local task = async.spawn(function()
            return db:transaction(function(tx) tx:run("UPDATE a SET balance = 1 WHERE id = 2") end)
        end)
        test.eq(task:wait(), true)
        local co = coroutine.wrap(function()
            return db:transaction(function(tx) tx:run("UPDATE a SET balance = 2 WHERE id = 2") end)
        end)
        test.eq(co(), true)
        test.eq(balances(db), {100, 2})
    end)

    test("an SQL function cannot finalize, reset or rebind the statement running it", function()
        local db = mem()
        assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (1), (2);"))
        local st
        assert(db:func("evil", function(x)
            if x == 1 then st:close() end
            return x
        end))
        st = assert(db:prepare("SELECT evil(x) AS v FROM t"))
        local _, message = st:one()
        test.ok(tostring(message):find("running", 1, true), tostring(message))
        assert(db:func("again", function(x) if x == 1 then st:one() end return x end))
        st = assert(db:prepare("SELECT again(x) AS v FROM t"))
        local _, m2 = st:one()
        test.ok(tostring(m2):find("running", 1, true), tostring(m2))
    end)

    test("a cached statement follows the schema after it changes", function()
        local db = mem()
        assert(db:exec("CREATE TABLE t (a, b); INSERT INTO t VALUES (1, 2);"))
        test.eq(db:one("SELECT * FROM t"), {a = 1, b = 2})
        assert(db:exec("ALTER TABLE t ADD COLUMN c DEFAULT 3"))
        test.eq(db:one("SELECT * FROM t"), {a = 1, b = 2, c = 3})
        assert(db:exec("ALTER TABLE t DROP COLUMN b"))
        test.eq(db:one("SELECT * FROM t"), {a = 1, c = 3})
        assert(db:exec("CREATE TABLE u (id); INSERT INTO u VALUES (7); CREATE TABLE v (x); INSERT INTO v VALUES (8);"))
        test.eq(db:one("SELECT * FROM u, v"), {id = 7, x = 8})
        assert(db:exec("ALTER TABLE v RENAME COLUMN x TO id"))
        local _, _, code, detail = db:one("SELECT * FROM u, v")
        test.eq({code, detail}, {"invalid", "columns"})
    end)

    test("a loop left with break is released when collected", function()
        local path, dir = temp_db()
        local db = assert(sqlite.open(path, {wal = false}))
        assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (1), (2);"))
        do
            for _ in assert(db:rows("SELECT x FROM t")) do break end
        end
        collectgarbage()
        collectgarbage()
        local other = assert(sqlite.open(path, {busy_timeout = 0}))
        assert(other:run("INSERT INTO t VALUES (3)"))                -- no read lock left behind
        other:close()
        db:close()
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("a value past the length limit is too_long, never a silent NULL", function()
        local db = assert(sqlite.open(":memory:", {untrusted = true}))
        assert(db:exec("CREATE TABLE t (x)"))
        local ok, _, code = db:run("INSERT INTO t VALUES (?)", ("x"):rep(17 * 1024 * 1024))
        test.eq({ok, code}, {nil, "too_long"})
        test.eq(db:value("SELECT count(*) AS n FROM t"), 0)
    end)

    test("no way around tx's rule: no raw connection, prepared statements, nested or swallowed failures", function()
        local db = accounts()
        local function moved(fn)
            local ok = db:transaction(fn)
            return {ok, balances(db)}
        end
        test.eq(rawget(setmetatable({}, {}), "db"), nil)
        local bad = "UPDATE a SET balance = -1 WHERE id = 1"
        local credit = "UPDATE a SET balance = balance + 500 WHERE id = 2"
        test.eq(moved(function(tx)
            test.eq(rawget(tx, "db"), nil)
            tx:run(credit)
            local st = tx:prepare(bad)
            st:run()
        end), {nil, {100, 0}})
        test.eq(moved(function(tx)
            tx:run(credit)
            pcall(tx.run, tx, bad)                                    -- swallowed: still never committed
        end), {nil, {100, 0}})
        test.eq(moved(function(tx)
            tx:run(credit)
            tx:transaction(function(t2) t2:run(bad) end)               -- raises out of fn
        end), {nil, {100, 0}})
    end)

    test("another task's prepared statement or loop during a transaction raises", function()
        local async = require("@std.async")
        local db = accounts()
        local st = assert(db:prepare("UPDATE a SET balance = 9 WHERE id = 2"))
        local other
        assert(db:transaction(function(tx)
            tx:run("UPDATE a SET balance = 1 WHERE id = 1")
            other = async.spawn(function() return pcall(st.run, st) end)
            async.sleep(0.01)
        end))
        local called, err = other:wait()
        test.eq(called, false)
        test.ok(tostring(err):find("another task", 1, true), tostring(err))
    end)

    test("after SQLite rolls the transaction back, later calls in fn fail; nothing autocommits", function()
        local db = accounts()
        assert(db:exec([[CREATE TRIGGER stop BEFORE UPDATE ON a WHEN NEW.balance = 7
                        BEGIN SELECT RAISE(ROLLBACK, 'stopped'); END;]]))
        local ok, message = db:transaction(function(tx)
            pcall(tx.run, tx, "UPDATE a SET balance = 7 WHERE id = 2")   -- SQLite ends the transaction
            pcall(tx.run, tx, "UPDATE a SET balance = 55 WHERE id = 1")  -- must not autocommit
        end)
        test.eq({ok, balances(db), db.conn:autocommit()}, {nil, {100, 0}, true})
        test.ok(message:find("stopped", 1, true), message)
    end)

    test("timeout is per statement, not per row", function()
        local db = assert(sqlite.open(":memory:", {timeout = 0.2}))
        local rows, _, code = db:all("WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c) SELECT x FROM c")
        test.eq({rows, code}, {nil, "timeout"})
    end)

    test("functions are kept per name and argument count", function()
        local db = mem()
        assert(db:func("f", function(a) return "one:" .. a end, {args = 1}))
        assert(db:func("f", function(a, b) return "two:" .. a .. b end, {args = 2}))
        test.eq({db:value("SELECT f(1) AS x"), db:value("SELECT f(1, 2) AS x")}, {"one:1", "two:12"})
    end)

    test("a huge busy_timeout waits instead of wrapping to none", function()
        local db = assert(sqlite.open(":memory:", {busy_timeout = math.huge}))
        test.eq(db:value("PRAGMA busy_timeout"), 2147483647)
    end)

    test("closing the last untrusted connection lifts its heap limit", function()
        local u = assert(sqlite.open(":memory:", {untrusted = true}))
        u:close()
        local db = mem()
        test.eq(db:value("SELECT length(randomblob(80000000)) AS n"), 80000000)
    end)

    test("options are type-checked; pragmas that act without a value are refused when untrusted", function()
        test.raises(function() sqlite.open(":memory:", {readonly = 1}) end, "readonly")
        test.raises(function() sqlite.open(":memory:", {foreign_keys = 0}) end, "foreign_keys")
        local db = assert(sqlite.open(":memory:", {untrusted = true}))
        for _, pragma in ipairs({"PRAGMA optimize", "PRAGMA wal_checkpoint", "PRAGMA shrink_memory"}) do
            local _, _, code = db:exec(pragma)
            test.eq(code, "permission", pragma)
        end
        test.eq(db:value("PRAGMA user_version"), 0)                  -- reading a setting is fine
    end)
end)

test.describe("for drivers", function()
    test("readonly: whether a statement only reads", function()
        local db = mem()
        assert(db:exec("CREATE TABLE t (x)"))
        test.eq({db:readonly("SELECT * FROM t"), db:readonly("INSERT INTO t VALUES (1)"),
                 db:readonly("PRAGMA user_version")}, {true, false, true})
        local _, _, code = db:readonly("SELEC")
        test.eq(code, "invalid")
        local st = assert(db:prepare("DELETE FROM t"))
        test.eq(st:readonly(), false)
    end)

    test("limit: the connection's limits", function()
        test.eq(mem():limit("variables"), 32766)
        test.eq(assert(sqlite.open(":memory:", {untrusted = true})):limit("variables"), 1000)
        test.raises(function() mem():limit("nope") end, "nope")
    end)
end)

test.describe("transactions (more)", function()
    test("fn's own nil, err wins over a failure it caught; both roll back", function()
        local db = accounts()
        local a, b = db:transaction(function(tx)
            tx:run("UPDATE a SET balance = 1 WHERE id = 1")
            pcall(tx.run, tx, "UPDATE a SET balance = -1 WHERE id = 1")
            return nil, "explained by fn"
        end)
        test.eq({a, b, balances(db)}, {nil, "explained by fn", {100, 0}})
    end)
end)
