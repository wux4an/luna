-- @std.schema (docs/specs/std-schema.md).
local int64 = require("@std.int64")
local schema = require("@std.schema")
local test = require("@std.test")

local function err_of(s, value)
    local result, err, code, errors = s:validate(value)
    assert(result == nil and code == "invalid", "expected an error")
    return err, errors
end

test.describe("scalars", function()
    test("strings", function()
        local s = schema.string({min = 2, max = 4, pattern = "^%l+$"})
        test.eq(s:validate("abc"), "abc")
        test.eq(err_of(s, 1), "must be a string")
        test.eq(err_of(s, "a"), "must be at least 2 characters")
        test.eq(err_of(s, "abcde"), "must be at most 4 characters")
        test.eq(err_of(s, "AB"), "must match ^%l+$")
        test.eq(schema.string({min = 2}):validate("ñé"), "ñé", "length in characters")
        local even = schema.string({match = function(v) return #v % 2 == 0, "must have an even length" end})
        test.eq(err_of(even, "abc"), "must have an even length")
    end)

    test("numbers and integers, with ranges", function()
        test.eq(err_of(schema.integer({min = 1, max = 65535}), 0), "must be an integer from 1 to 65535")
        test.eq(err_of(schema.integer({min = 1}), 1.5), "must be an integer of at least 1")
        test.eq(err_of(schema.number({max = 1}), 2), "must be a number of at most 1")
        test.eq(err_of(schema.number(), 0 / 0), "must be a number")
        test.eq(err_of(schema.integer(), math.huge), "must be an integer")
        test.ok(schema.integer():validate(int64("9007199254740993")) == int64("9007199254740993"))
        test.eq(err_of(schema.integer({max = 10}), int64("11")), "must be an integer of at most 10")
        test.eq(schema.number():validate(2.5), 2.5)
    end)

    test("booleans, literals, one_of, any", function()
        test.eq({schema.boolean():validate(false)}, {false})
        test.eq(err_of(schema.boolean(), "yes"), "must be true or false")
        test.eq(err_of(schema.literal("v1"), "v2"), 'must be "v1"')
        test.eq(err_of(schema.one_of({"dev", "prod"}), "test"), 'must be one of "dev", "prod"')
        test.eq(schema.any():validate({1}), {1})
    end)
end)

test.describe("tables", function()
    local Config = schema.table({
        name = schema.string({min = 1}),
        server = schema.table({
            host = schema.string({default = "localhost"}),
            port = schema.integer({min = 1, max = 65535}),
            tls = schema.optional(schema.boolean()),
        }),
        tags = schema.list(schema.string(), {max = 2}),
        mode = schema.one_of({"dev", "prod"}, {default = "dev"}),
    }, {strict = true})

    test("defaults filled, the input untouched", function()
        local input = {name = "app", server = {port = 80}, tags = {"a"}}
        local config = assert(Config:validate(input))
        test.eq(config, {name = "app", server = {host = "localhost", port = 80}, tags = {"a"}, mode = "dev"})
        test.eq(input.server.host, nil)
        test.ok(config.server ~= input.server)
    end)

    test("every error, with its path, in a stable order", function()
        local err, errors = err_of(Config, {name = "", server = {port = 0, extra = 1}, tags = {"a", 2, "c"}, bad = true})
        test.eq(err, "bad: unknown key")
        local texts = {}
        for i, e in ipairs(errors) do texts[i] = e.text end
        test.eq(texts, {
            "bad: unknown key",
            "name: must be at least 1 characters",
            "server.port: must be an integer from 1 to 65535",
            "tags: must have at most 2 items",
        })
        _, errors = err_of(Config, {name = "x", server = {port = "80"}, tags = {1}})
        texts = {}
        for i, e in ipairs(errors) do texts[i] = e.text end
        test.eq(texts, {"server.port: must be an integer from 1 to 65535", "tags[1]: must be a string"})
        test.eq(errors[1].path, "server.port")
    end)

    test("required fields, non-identifier keys, strict and rest", function()
        test.eq(err_of(Config, {server = {port = 1}, tags = {}}), "name: required")
        local s = schema.table({["a b"] = schema.string()})
        test.eq(err_of(s, {["a b"] = 1}), '["a b"]: must be a string')
        local open = schema.table({a = schema.integer()})
        test.eq(open:validate({a = 1, b = "kept"}), {a = 1, b = "kept"})
        local rest = schema.table({}, {rest = schema.integer()})
        test.eq(err_of(rest, {x = 1, y = "n"}), "y: must be an integer")
        test.eq(err_of(schema.table({}), {1, 2}), "must be a table", "a list is not a table")
        test.eq(err_of(schema.table({}, {plain = true}), setmetatable({}, {})), "must be a table")
    end)

    test("order of fields", function()
        local s = schema.table({b = schema.string(), a = schema.string()}, {order = {"b", "a"}})
        test.eq(err_of(s, {}), "b: required")
        test.eq(err_of(schema.table({b = schema.string(), a = schema.string()}), {}), "a: required", "sorted by default")
    end)

    test("a default table gets its fields' defaults", function()
        local s = schema.table({build = schema.table({out = schema.string({default = "dist"})}, {default = {}})})
        test.eq(s:validate({}), {build = {out = "dist"}})
    end)
end)

test.describe("lists, maps, combinators", function()
    test("lists and maps", function()
        test.eq(err_of(schema.list(schema.integer(), {min = 1}), {}), "must have at least 1 items")
        test.eq(err_of(schema.list(schema.integer()), {a = 1}), "must be a list")
        local m = schema.map(schema.string({pattern = "^%l+$"}), schema.integer())
        test.eq(m:validate({a = 1, b = 2}), {a = 1, b = 2})
        test.eq(err_of(m, {a = 1, B = "x"}), "B: must match ^%l+$")
    end)

    test("optional, nullable, union, custom", function()
        local null = setmetatable({}, {})
        local s = schema.table({a = schema.optional(schema.integer()), b = schema.nullable(schema.integer(), null)})
        test.eq(s:validate({b = null}), {b = null})
        test.eq(err_of(s, {}), "b: required")
        local u = schema.union(schema.integer(), schema.string())
        test.eq({u:validate(1), u:validate("x")}, {1, "x"})
        test.eq(err_of(u, true), "does not match any alternative")
        local even = schema.custom(function(v) return type(v) == "number" and v % 2 == 0, "must be even" end)
        test.eq(err_of(even, 3), "must be even")
        local upper = schema.custom(function(v) return true, v:upper() end)
        test.eq(upper:validate("a"), "A", "a custom check may transform")
    end)

    test("messages and check", function()
        local s = schema.integer({messages = {type = "a port, please"}})
        test.eq(err_of(s, "x"), "a port, please")
        test.eq(err_of(schema.table({x = schema.integer({messages = {required = "missing x"}})}), {}), "x: missing x")
        test.raises(function() schema.string():check(1) end, "must be a string")
        test.eq(schema.string():check("ok"), "ok")
        test.raises(function() schema.table({a = 1}) end, "is not a schema")
        test.ok(require("std.schema") == schema)
    end)
end)
