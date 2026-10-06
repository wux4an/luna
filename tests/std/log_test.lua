-- @std.log (docs/specs/std-log.md): exact records with a fixed clock, written
-- to a temporary file; the environment variables through child programs.
local env = require("@std.env")
local fs = require("@std.fs")
local json = require("@std.json")
local log = require("@std.log")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local NOW = 1790000000.25 -- 2026-09-21T14:13:20.250Z

-- Runs fn with every record going to a file and the given options; returns
-- what was written.
local function capture(opts, fn)
    local path = assert(fs.temp_file())
    local file = assert(fs.open(path, "w"))
    local base = {output = file, clock = function() return NOW end, level = "info", format = "text", color = false,
                  modules = {}, time = "utc"}
    for key, value in pairs(opts or {}) do base[key] = value end
    log.configure(base)
    local ok, err = pcall(fn)
    log.configure({output = fs.stderr, clock = os.time, level = "info", format = "text", color = "auto",
                   modules = {}, time = "utc"})
    file:close()
    local text = assert(fs.read(path))
    fs.remove(path)
    assert(ok, err)
    return text
end

test.describe("text", function()
    test("time, level, message and fields", function()
        test.eq(capture(nil, function() log.info("server started", {port = 8080}) end),
                "2026-09-21T14:13:20.250Z INFO  server started port=8080\n")
    end)

    test("named loggers: the name, their fields first, then the call's", function()
        local db = log.named("db", {pool = "main", zone = "a"})
        test.eq(capture({level = "debug"}, function() db.debug("query", {sql = "select 1", ms = 12, zone = "b"}) end),
                '2026-09-21T14:13:20.250Z DEBUG db: query pool=main ms=12 sql="select 1" zone=b\n')
    end)

    test("with adds fields; the parent is unchanged", function()
        local parent = log.named("http", {a = 1})
        local child = parent:with({b = 2})
        test.eq(capture(nil, function()
            child.warn("x")
            parent.error("y")
            log.with({c = 3}).info("z")
        end), table.concat({
            "2026-09-21T14:13:20.250Z WARN  http: x a=1 b=2",
            "2026-09-21T14:13:20.250Z ERROR http: y a=1",
            "2026-09-21T14:13:20.250Z INFO  z c=3", ""}, "\n"))
    end)

    test("values: quoted when needed, tables inspected", function()
        test.eq(capture({time = false}, function()
            log.info("v", {s = "a b", e = "", q = 'say "hi"', n = 1.5, b = true, t = {1, x = 2}, nl = "a\nb"})
        end), 'INFO  v b=true e="" n=1.5 nl="a\\nb" q="say \\"hi\\"" s="a b" t={1, x = 2}\n')
    end)

    test("local time", function()
        local text = capture({time = "local"}, function() log.info("t") end)
        assert(text:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d%.250[+-]%d%d:%d%d INFO  t\n$"), text)
    end)

    test("colors", function()
        test.eq(capture({color = true, time = false}, function() log.error("bad", {k = 1}) end),
                "\27[1;31mERROR\27[0m bad \27[2mk=\27[0m1\n")
        -- auto: the output is a file, not a terminal.
        test.eq(capture({color = "auto", time = false}, function() log.info("x") end), "INFO  x\n")
    end)
end)

test.describe("levels", function()
    test("the lowest level written, and off", function()
        test.eq(capture({level = "warn", time = false}, function()
            log.trace("1"); log.debug("2"); log.info("3"); log.warn("4"); log.error("5")
        end), "WARN  4\nERROR 5\n")
        test.eq(capture({level = "off"}, function() log.error("x") end), "")
        test.eq(capture({level = "trace", time = false}, function() log.trace("t") end), "TRACE t\n")
    end)

    test("per module, a parent's level applies to its children", function()
        test.eq(capture({level = "warn", modules = {db = "debug", ["db.slow"] = "error"}, time = false}, function()
            log.named("db").debug("a")
            log.named("db.pool").debug("b")
            log.named("db.slow").warn("c")
            log.named("http").info("d")
        end), "DEBUG db: a\nDEBUG db.pool: b\n")
    end)

    test("enabled", function()
        capture({level = "info", modules = {db = "trace"}}, function()
            test.eq({log.enabled("debug"), log.enabled("info"), log.enabled("trace", "db.x")}, {false, true, true})
        end)
        test.raises(function() log.enabled("verbose") end, "unknown level verbose")
    end)
end)

test.describe("json", function()
    test("one object per line, in a fixed order", function()
        test.eq(capture({format = "json"}, function()
            log.named("db", {pool = "main"}).warn("slow", {ms = 1200, tags = {"a"}})
        end), '{"time":"2026-09-21T14:13:20.250Z","level":"warn","logger":"db","msg":"slow","pool":"main",'
            .. '"ms":1200,"tags":["a"]}\n')
    end)

    test("valid JSON Lines that json.lines reads back", function()
        local text = capture({format = "json", level = "trace"}, function()
            for i = 1, 3 do log.info("n", {i = i, s = "q\"\n"}) end
            log.debug("odd", {f = print, cycle = setmetatable({}, {__index = function() end}), [1] = "one"})
        end)
        local records = {}
        for record in json.lines(text) do records[#records + 1] = record end
        test.eq(#records, 4)
        test.eq({records[2].i, records[2].s}, {2, "q\"\n"})
        assert(records[4].f:match("^function"), records[4].f) -- json: tostring
        test.eq(records[4]["1"], "one")
    end)
end)

test.describe("never failing", function()
    test("values that cannot be encoded, a non-string message, non-table fields", function()
        local cycle = {}
        cycle.self = cycle
        local text = capture({time = false}, function()
            log.info("c", {cycle = cycle, f = print, nan = 0 / 0})
            log.info(42, "plain")
            log.info({1})
        end)
        test.eq(text:match("^[^\n]*"), "INFO  c cycle={self = <cycle>} f=<function> nan=nan")
        assert(text:find("\nINFO  42 value=plain\nINFO  {1}\n", 1, true), text)
        text = capture({format = "json", time = false}, function() log.info("c", {cycle = cycle, nan = 0 / 0}) end)
        local record = json.decode(text)
        test.eq(record.msg, "c")
        assert(type(record.cycle) == "string" and type(record.nan) == "string", text)
    end)

    test("a broken output does not raise", function()
        local broken = {write = function() error("disk full") end}
        log.configure({output = broken})
        log.info("lost")
        log.configure({output = fs.stderr})
    end)

    test("bad configuration raises", function()
        test.raises(function() log.configure({level = "loud"}) end, "unknown level loud")
        test.raises(function() log.configure({format = "xml"}) end, "format must be")
        test.raises(function() log.configure({colour = true}) end, "unknown option 'colour'")
        test.raises(function() log.named(1) end, "string expected")
    end)
end)

test.describe("environment", function()
    local dir = assert(fs.temp_dir())
    local script = dir .. "/s.lua"
    assert(fs.write(script, [[
local log = require("@std.log")
log.configure({time = false, level = "error", format = "text"})
log.info("a")
log.named("db").debug("b")
log.named("http").warn("c")
]]))
    local function run(vars)
        local result = assert(process.run({LUNA, "run", script}, {env = vars}))
        return result.stderr
    end

    test("LUNA_LOG sets the level and modules, over configure", function()
        test.eq(run({LUNA_LOG = "info,db=debug"}), "INFO  a\nDEBUG db: b\nWARN  http: c\n")
        test.eq(run({}), "")
    end)

    test("LUNA_LOG_FORMAT=json", function()
        test.eq(run({LUNA_LOG = "warn", LUNA_LOG_FORMAT = "json"}), '{"level":"warn","logger":"http","msg":"c"}\n')
    end)

    test("invalid entries are reported once and ignored", function()
        test.eq(run({LUNA_LOG = "loud,info"}),
                "WARN  log: invalid entry in LUNA_LOG or LUNA_LOG_FORMAT ignored entry=loud\nINFO  a\nWARN  http: c\n")
    end)

    fs.remove(dir, {recursive = true})
end)
