-- @std.yaml (docs/specs/std-yaml.md): the YAML 1.2 Core Schema, anchors,
-- merges, tags, documents, errors, and the YAML test suite (fetched into
-- build/testdata/ through scripts/deps.lock; tests run from the
-- repository root).
local fs = require("@std.fs")
local int64 = require("@std.int64")
local json = require("@std.json")
local test = require("@std.test")
local yaml = require("@std.yaml")

local SUITE = "build/testdata/yaml-test-suite"

local function decode(text, opts)
    local v, err = yaml.decode(text, opts)
    if v == nil then error(err, 2) end
    return v
end

local function invalid(text)
    local v, err, code = yaml.decode(text)
    test.eq({v, code}, {nil, "invalid"})
    return err
end

test.describe("YAML 1.2 Core Schema", function()
    test("null and booleans; the YAML 1.1 forms are strings", function()
        local v = decode("[null, Null, NULL, ~, true, True, TRUE, false, False, FALSE, yes, no, on, off, y, n]")
        test.eq(v, yaml.array({yaml.null, yaml.null, yaml.null, yaml.null, true, true, true,
            false, false, false, "yes", "no", "on", "off", "y", "n"}))
        test.eq(decode("a:\nb: ~"), {a = yaml.null, b = yaml.null})
    end)

    test("integers: decimal, 0o, 0x; 0777 is decimal", function()
        test.eq(decode("[0, 12, -3, +4, 0o17, 0x1F, 0xff, 0777, 1_000, 0b101, 0o8]"),
            yaml.array({0, 12, -3, 4, 15, 31, 255, 777, "1_000", "0b101", "0o8"}))
    end)

    test("integers beyond 2^53 are int64; beyond int64, floats", function()
        local v = decode("[9007199254740992, 9007199254740993, -9223372036854775808, 0x7fffffffffffffff, 9223372036854775808, 0x10000000000000000]")
        test.eq(v[1], 2 ^ 53)
        test.ok(v[2] == int64("9007199254740993"))
        test.ok(v[3] == int64("-9223372036854775808"))
        test.ok(v[4] == int64("9223372036854775807"))
        test.eq(v[5], 2 ^ 63)
        test.eq(v[6], 2 ^ 64)
    end)

    test("floats", function()
        local v = decode("[1.5, -0.25, .5, 1., 1e3, 2.5E-1, .inf, -.Inf, +.INF, 1e, 1.2.3, .]")
        test.eq({v[1], v[2], v[3], v[4], v[5], v[6]}, {1.5, -0.25, 0.5, 1, 1000, 0.25})
        test.eq({v[7], v[8], v[9]}, {math.huge, -math.huge, math.huge})
        test.eq({v[10], v[11], v[12]}, {"1e", "1.2.3", "."})
        local nan = decode(".nan")
        test.ok(nan ~= nan)
    end)

    test("quoted and block scalars are strings", function()
        test.eq(decode([==[["12", '~', "true", ""]]==]), yaml.array({"12", "~", "true", ""}))
        test.eq(decode("a: |\n  line 1\n  line 2\nb: >\n  folded\n  text\n"), {a = "line 1\nline 2\n", b = "folded text\n"})
    end)
end)

test.describe("collections", function()
    test("sequences are marked arrays; null keeps its place", function()
        local list = decode("- 1\n- ~\n- 3\n")
        test.eq(#list, 3)
        test.ok(list[2] == yaml.null)
        test.ok(getmetatable(list) == getmetatable(yaml.array()))
        test.ok(getmetatable(decode("[]")) == getmetatable(yaml.array()))
        test.eq(getmetatable(decode("{}")), nil)
    end)

    test("keys keep their type", function()
        test.eq(decode("1: a\ntrue: b\n1.5: c\nx: d\n"), {[1] = "a", [true] = "b", [1.5] = "c", x = "d"})
    end)

    test("duplicate and NaN keys are invalid", function()
        test.eq(invalid("a: 1\nb: 2\na: 3"), "yaml.decode: line 3, column 1: duplicate key 'a'")
        test.eq(invalid("{1: a, 1: b}"), "yaml.decode: line 1, column 8: duplicate key")
        test.ok(invalid(".nan: 1"):find("NaN cannot be a key", 1, true))
    end)

    test("nesting is limited to 1000 levels", function()
        test.eq(#decode(("["):rep(1000) .. ("]"):rep(1000)), 1)
        test.eq(invalid(("["):rep(1001) .. ("]"):rep(1001)),
            "yaml.decode: line 1, column 1001: nesting deeper than 1000 levels")
    end)
end)

test.describe("anchors, aliases and merges", function()
    test("an alias is the same table", function()
        local v = decode("base: &b {x: 1}\nuse: *b\nlist: [*b, *b]\nname: &n luna\ncopy: *n\n")
        test.ok(v.use == v.base and v.list[1] == v.base and v.list[2] == v.base)
        test.eq(v.copy, "luna")
        local cycle = decode("&a [1, *a]")
        test.ok(cycle[2] == cycle, "an anchor is visible inside its own node")
    end)

    test("billion laughs cost nothing", function()
        local lines = {"a0: &a0 [lol, lol, lol, lol, lol, lol, lol, lol, lol]"}
        for i = 1, 30 do
            local refs = ("*a%d, "):format(i - 1):rep(9):sub(1, -3)
            lines[#lines + 1] = ("a%d: &a%d [%s]"):format(i, i, refs)
        end
        local v = decode(table.concat(lines, "\n"))
        test.ok(v.a30[1] == v.a29 and v.a1[9] == v.a0)
    end)

    test("unknown aliases are invalid; anchors are per document", function()
        test.eq(invalid("a: *nope"), "yaml.decode: line 1, column 4: unknown alias *nope")
        test.eq(select(3, yaml.decode_all("--- &a 1\n--- *a\n")), "invalid")
    end)

    test("merges: own keys first, then earlier merged mappings", function()
        local v = decode([[
base: &base {a: 1, b: 1, c: 1}
more: &more {b: 2, d: 2}
one:
  <<: *base
  name: one
two:
  c: own
  <<: [*more, *base]
quoted:
  "<<": *base
]])
        test.eq(v.one, {a = 1, b = 1, c = 1, name = "one"})
        test.eq(v.two, {a = 1, b = 2, c = "own", d = 2})
        test.eq(v.quoted, {["<<"] = {a = 1, b = 1, c = 1}}, "a quoted << is an ordinary key")
        test.ok(invalid("a:\n  <<: 1\n"):find("a merge (<<) takes a mapping or a list of mappings", 1, true))
        test.ok(invalid("a:\n  <<: [1]\n"):find("a merge (<<) takes", 1, true))
    end)
end)

test.describe("tags", function()
    test("the YAML tags", function()
        local v = decode("[!!str 12, !!int '42', !!float 1, !!float '2.5', !!bool 'true', !!null '', ! 7, !!seq [], !!map {}]")
        test.eq(v, yaml.array({"12", 42, 1, 2.5, true, yaml.null, "7", yaml.array(), {}}))
        test.eq(invalid("!!int abc"), "yaml.decode: line 1, column 1: invalid !!int value 'abc'")
        test.eq(invalid("!!bool yes"), "yaml.decode: line 1, column 1: invalid !!bool value 'yes'")
        test.eq(invalid("!!seq abc"), "yaml.decode: line 1, column 1: !!seq on a scalar")
        test.eq(invalid("!!map [1]"), "yaml.decode: line 1, column 1: !!map on a sequence")
    end)

    test("!!binary is base64", function()
        test.eq(decode("!!binary |\n  bHVu\n  YQ==\n"), "luna")
        test.ok(invalid("!!binary '%%%'"):find("invalid !!binary value", 1, true))
    end)

    test("other tags: opts.tags, else invalid", function()
        local opts = {tags = {
            ["!point"] = function(v) return {x = v[1], y = v[2]} end,
            ["!!set"] = function(v) local set = {} for k in pairs(v) do set[k] = true end return set end,
            ["!upper"] = function(s) return s:upper() end,
        }}
        test.eq(decode("p: !point [1, 2]\ns: !!set {a, b}\nu: !upper luna\n", opts),
            {p = {x = 1, y = 2}, s = {a = true, b = true}, u = "LUNA"})
        test.eq(invalid("a: !point [1, 2]"), "yaml.decode: line 1, column 4: unknown tag !point")
        test.eq(invalid("!!omap []"), "yaml.decode: line 1, column 1: unknown tag !!omap")
        test.raises(function() yaml.decode("!x 1", {tags = {["!x"] = function() error("boom") end}}) end, "boom")
    end)
end)

test.describe("documents and errors", function()
    test("decode reads the first document; decode_all every one", function()
        test.eq(decode("--- 1\n--- 2\n"), 1)
        test.eq(yaml.decode_all("--- 1\n--- [a]\n...\n--- {b: ~}\n"), {1, yaml.array({"a"}), {b = yaml.null}})
        test.ok(decode("") == yaml.null)
        test.ok(decode("# only a comment\n") == yaml.null)
        test.eq(yaml.decode_all(""), {})
    end)

    test("messages have line and column", function()
        test.eq(invalid("a: b: c"), "yaml.decode: line 1, column 5: mapping values are not allowed in this context")
        test.eq(invalid("a:\n\t- b"),
            "yaml.decode: line 2, column 1: found character that cannot start any token (while scanning for the next token)")
        test.eq(select(2, yaml.decode_all("--- 1\n--- [\n")),
            "yaml.decode_all: line 3, column 1: did not find expected node content (while parsing a flow node)")
    end)

    test("real files", function()
        local workflow = decode([[
name: CI
on:
  push:
    branches: [main]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: |
          xmake
          xmake smoke
]])
        test.eq(workflow.on.push.branches, yaml.array({"main"}), "'on' is a string key, not true")
        test.eq(workflow.jobs.test.steps[2].run, "xmake\nxmake smoke\n")
        local compose = decode([[
x-common: &common
  restart: unless-stopped
  environment:
    TZ: UTC
services:
  web:
    <<: *common
    image: "nginx:1.27"
    ports: ["8080:80"]
  db:
    <<: *common
    image: postgres:17
]])
        test.eq(compose.services.web.restart, "unless-stopped")
        test.ok(compose.services.db.environment == compose["x-common"].environment)
        test.eq(compose.services.web.ports, yaml.array({"8080:80"}))
    end)

    test("arguments, markers and the alias", function()
        test.raises(function() yaml.decode(1) end, "string expected")
        test.raises(function() yaml.decode("a", {tags = 1}) end, "opts.tags must be a table")
        test.raises(function() yaml.array(setmetatable({}, {})) end, "already has a metatable")
        test.eq(tostring(yaml.null), "yaml.null")
        test.ok(require("std.yaml") == yaml)
    end)
end)

-- The YAML test suite: every valid case gives the value of its in.json,
-- every invalid one is rejected, except where libyaml 0.2.5 (the parser)
-- or a decision of the spec says otherwise.
local KNOWN = {}
local function known(reason, ids)
    for id in ids:gmatch("%S+") do KNOWN[id] = reason end
end
known("libyaml 0.2.5 rejects this valid document", [[
    2JQS 2LFX 2SXE 4ABK 4MUZ/00 4MUZ/01 4MUZ/02 58MP 5MUD 5T43 6BCT 6CA3 6LVF 6M2F 7Z25 8XYN 96NN/00 96NN/01
    9SA2 A2M4 BEC7 CFD4 DBG4 DK3J DK95/00 DK95/03 DK95/04 FP8R FRK4 HM87/00 HWV9 K3WX M2N8/00 M7A3 MUS6/05
    MUS6/06 NHX8 NJ66 NKF9 Q5MG QT73 R4YG S3PD SM9W/01 UKK6/00 UT92 VJP3/01 W4TN W5VH Y79Y/001 Y79Y/010]])
known("libyaml 0.2.5 accepts this invalid document", [[
    9C9N 9HCY 9JBA CVW2 DK95/01 EB22 G5U8 MUS6/00 MUS6/01 QB6E RHX7 S98Z SU5Z X4QW Y79Y/003 YJV2]])
known("libyaml 0.2.5 reads it differently (scanner)", "652Z HM87/01 JEF9/02 L24T/01 Y2GN")
known("the same node as two keys is a duplicate key", "X38W")

local NULL = {}

-- Plain tables with one null, so values from YAML and from JSON compare.
local function plain(v)
    if v == yaml.null or v == json.null then return NULL end
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[plain(k)] = plain(x) end
    return out
end

local function same(a, b)
    if a == b then return true end
    if type(a) == "number" and type(b) == "number" then return a ~= a and b ~= b end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- in.json holds one JSON value per document, one after the other.
local function json_documents(text)
    local documents, lines = {}, {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line
        local chunk = table.concat(lines, "\n")
        if not chunk:match("%S") then
            lines = {}
        else
            local v = json.decode(chunk)
            if v ~= nil then
                documents[#documents + 1] = plain(v)
                lines = {}
            end
        end
    end
    return documents
end

-- Every case: {id, yaml, json?, error}. Case directories are named by a
-- four-character id, with numbered subdirectories for variants.
local function suite_cases()
    local cases = {}
    local function add(dir, id)
        local text = fs.read(dir .. "/in.yaml")
        if text then
            cases[#cases + 1] = {id = id, yaml = text, json = fs.read(dir .. "/in.json"),
                error = fs.is_file(dir .. "/error")}
        end
    end
    for _, id in ipairs(assert(fs.list(SUITE), "yaml-test-suite missing: build with xmake, run from the root")) do
        if id:match("^[%dA-Z][%dA-Z][%dA-Z][%dA-Z]$") then
            local dir = SUITE .. "/" .. id
            if fs.is_file(dir .. "/in.yaml") then
                add(dir, id)
            else
                for _, sub in ipairs(fs.list(dir) or {}) do add(dir .. "/" .. sub, id .. "/" .. sub) end
            end
        end
    end
    return cases
end

test("the YAML test suite", function()
    -- The suite's tags are only syntax: any tag keeps its value.
    local any_tag = {tags = setmetatable({}, {__index = function() return function(v) return v end end})}
    local ran, failures = 0, {}
    for _, case in ipairs(suite_cases()) do
        if not KNOWN[case.id] then
            ran = ran + 1
            local documents, err = yaml.decode_all(case.yaml, any_tag)
            local problem
            if case.error then
                if documents then problem = "accepted" end
            elseif not documents then
                problem = err
            elseif case.json and not same(plain(documents), json_documents(case.json)) then
                problem = "different value"
            end
            if problem then failures[#failures + 1] = case.id .. ": " .. problem end
        end
    end
    test.ok(ran > 300, "cases run: " .. ran)
    test.eq(failures, {})
end)
