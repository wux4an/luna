-- @std.ini (docs/specs/std-ini.md): decoding, encoding, and documents that
-- keep comments and order when a program edits a file.
local ini = require("@std.ini")
local test = require("@std.test")

local SAMPLE = [[
; global settings
name = demo
debug: no

[server]
host = example.com   ; the public name
port = 8080
path = "/srv/app ; data"

[db.main]
user = 'admin'
]]

test.describe("decode", function()
    test("sections, keys, separators, quotes and comments", function()
        local t = assert(ini.decode(SAMPLE))
        test.eq(t, {
            [""] = {name = "demo", debug = "no"},
            server = {host = "example.com", port = "8080", path = "/srv/app ; data"},
            ["db.main"] = {user = "admin"},
        })
    end)

    test("options: root, comments, separators", function()
        test.eq(assert(ini.decode("a = 1\n[s]\nb = 2\n", {root = "_"})), {_ = {a = "1"}, s = {b = "2"}})
        test.eq(assert(ini.decode("// note\nk = v // x\n", {comments = {"//"}})), {[""] = {k = "v"}})
        test.eq(assert(ini.decode("k: v=w\n", {separators = {":"}})), {[""] = {k = "v=w"}})
        test.eq(assert(ini.decode("k = a;b\n")), {[""] = {k = "a;b"}}, "inline comments need whitespace before")
        test.eq(assert(ini.decode("k =\n")), {[""] = {k = ""}})
        test.eq(assert(ini.decode("[s]\r\nk = v\r\n")), {s = {k = "v"}})
    end)

    test("duplicates", function()
        local text = "k = 1\nk = 2\n"
        test.eq(assert(ini.decode(text)), {[""] = {k = "2"}})
        test.eq(assert(ini.decode(text, {duplicates = "first"})), {[""] = {k = "1"}})
        test.eq(assert(ini.decode(text, {duplicates = "list"})), {[""] = {k = {"1", "2"}}})
        local v, message, code = ini.decode(text, {duplicates = "error"})
        test.eq({v, code}, {nil, "invalid"})
        test.ok(message:find("line 2", 1, true), message)
        test.eq(assert(ini.decode("[s]\na = 1\n[t]\n[s]\nb = 2\n")), {s = {a = "1", b = "2"}, t = {}})
    end)

    test("malformed lines name their line", function()
        for _, c in ipairs({{"[open\n", 1}, {"a = 1\njust words\n", 2}, {"= value\n", 1}, {"k = \"unterminated\n", 1}}) do
            local v, message, code = ini.decode(c[1])
            test.eq({v, code}, {nil, "invalid"}, c[1])
            test.ok(message:find("line " .. c[2], 1, true), message)
        end
    end)
end)

test.describe("encode", function()
    test("root keys first, then sections, sorted", function()
        test.eq(ini.encode({[""] = {b = "2", a = "1"}, z = {k = "v"}, m = {x = "1", y = "a ; b"}}),
            "a = 1\nb = 2\n\n[m]\nx = 1\ny = \"a ; b\"\n\n[z]\nk = v\n")
        test.eq(ini.encode({s = {list = {"1", "2"}, n = 3, ok = true}}), "[s]\nlist = 1\nlist = 2\nn = 3\nok = true\n")
        test.eq(ini.decode(ini.encode({s = {v = "  spaced  "}})), {s = {v = "  spaced  "}})
        test.eq(ini.encode({s = {v = [[both ' and "]]}}), "[s]\nv = both ' and \"\n", "no quoting needed")
        test.raises(function() ini.encode({s = {v = [[ both ' and " ]]}}) end, "quote")
    end)
end)

test.describe("documents", function()
    test("editing one value changes exactly that line", function()
        local doc = assert(ini.parse(SAMPLE))
        test.eq(doc:get("server", "port"), "8080")
        doc:set("server", "port", "9090")
        test.eq(doc:tostring(), (SAMPLE:gsub("port = 8080", "port = 9090")))
        doc:set("server", "host", "new.example.com")
        test.ok(doc:tostring():find("host = new.example.com   ; the public name", 1, true), "inline comment kept")
    end)

    test("new keys and sections; removal", function()
        local doc = assert(ini.parse(SAMPLE))
        doc:set("server", "timeout", "30")
        doc:set("cache", "size", "1 MB")
        doc:set("", "version", "2")
        doc:remove("db.main", "user")
        doc:remove("server", "path")
        test.eq(doc:tostring(), [[
; global settings
name = demo
debug: no
version = 2

[server]
host = example.com   ; the public name
port = 8080
timeout = 30

[db.main]

[cache]
size = 1 MB
]])
        doc:remove("db.main")
        test.eq(doc:sections(), {"server", "cache"})
        test.eq(doc:keys("server"), {"host", "port", "timeout"})
        test.eq(doc:get("db.main", "user"), nil)
        test.eq(assert(ini.decode(doc:tostring())).cache, {size = "1 MB"})
    end)

    test("values that need quotes are quoted; line endings kept", function()
        local doc = assert(ini.parse("[s]\r\nk = v\r\n"))
        doc:set("s", "k", "a # b")
        test.eq(doc:tostring(), "[s]\r\nk = \"a # b\"\r\n")
        test.eq(assert(ini.decode(doc:tostring())).s.k, "a # b")
    end)

    test("the alias", function()
        test.ok(require("std.ini") == ini)
        test.raises(function() ini.decode(1) end, "string expected")
    end)
end)
