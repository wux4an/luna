-- @std.tablex (docs/specs/std-tablex.md).
local tablex = require("@std.tablex")
local test = require("@std.test")

local function frozen(t)
    return setmetatable({}, {__index = t, __newindex = function() error("changed") end})
end

test.describe("keys and shape", function()
    test("keys, values and items in a stable order", function()
        local t = {b = 2, a = 1, [2] = "two", [1] = "one", [true] = "t"}
        test.eq(tablex.keys(t), {1, 2, "a", "b", true})
        test.eq(tablex.values(t), {"one", "two", 1, 2, "t"})
        test.eq(tablex.items({b = 2, a = 1}), {{"a", 1}, {"b", 2}})
        test.eq(tablex.keys({}), {})
    end)

    test("size, is_empty, is_list", function()
        test.eq({tablex.size({1, 2, x = 3}), tablex.size({})}, {3, 0})
        test.eq({tablex.is_empty({}), tablex.is_empty({false})}, {true, false})
        test.eq({tablex.is_list({1, 2}), tablex.is_list({}), tablex.is_list({1, nil, 3}), tablex.is_list({x = 1})},
            {true, true, false, false})
    end)
end)

test.describe("functional", function()
    test("map, filter, reduce on lists and maps", function()
        test.eq(tablex.map({1, 2, 3}, function(x) return x * 2 end), {2, 4, 6})
        test.eq(tablex.map({a = 1}, function(v, k) return k .. v end), {a = "a1"})
        test.eq(tablex.filter({1, 2, 3, 4}, function(x) return x % 2 == 0 end), {2, 4})
        test.eq(tablex.filter({a = 1, b = 2}, function(v) return v > 1 end), {b = 2})
        test.eq(tablex.reduce({1, 2, 3}, function(acc, x) return acc + x end, 0), 6)
        test.eq(tablex.reduce({1, 2, 3}, function(acc, x) return acc + x end), 6, "the first item as init")
        test.raises(function() tablex.reduce({}, function() end) end, "empty")
    end)

    test("find, any, all, count", function()
        local list = {3, 5, 8, 9}
        test.eq({tablex.find(list, function(x) return x % 2 == 0 end)}, {8, 3})
        test.eq(tablex.find(list, function(x) return x > 100 end), nil)
        test.eq({tablex.any(list, function(x) return x > 8 end), tablex.all(list, function(x) return x > 2 end)},
            {true, true})
        test.eq(tablex.count(list, function(x) return x > 4 end), 3)
        test.eq({tablex.any({}, function() return true end), tablex.all({}, function() return false end)}, {false, true})
    end)
end)

test.describe("copy, equal, merge", function()
    test("shallow and deep copies keep cycles and sharing", function()
        local shared = {x = 1}
        local t = {a = shared, b = shared, list = {1, 2}}
        t.self = t
        local shallow = tablex.copy(t)
        test.ok(shallow ~= t and shallow.a == shared)
        local deep = tablex.copy(t, {deep = true})
        test.ok(deep.a ~= shared and deep.a == deep.b, "sharing kept")
        test.ok(deep.self == deep, "cycles kept")
        test.eq(deep.list, {1, 2})
        local mt = {}
        local with = setmetatable({}, mt)
        test.eq(getmetatable(tablex.copy(with)), nil)
        test.ok(getmetatable(tablex.copy(with, {metatables = true})) == mt)
    end)

    test("deep equality", function()
        test.ok(tablex.equal({a = {1, {b = 2}}}, {a = {1, {b = 2}}}))
        test.ok(not tablex.equal({a = 1}, {a = 1, b = 2}))
        test.ok(tablex.equal({0 / 0}, {0 / 0}), "NaN equals NaN")
        local a, b = {}, {}
        a.self, b.self = a, b
        test.ok(tablex.equal(a, b), "cycles")
        test.ok(tablex.equal(setmetatable({1}, {}), {1}), "metatables ignored")
        test.ok(tablex.equal(1, 1) and not tablex.equal(1, "1"))
    end)

    test("merge: later tables win; deep_merge merges maps, replaces lists", function()
        local defaults = {port = 80, tls = {on = false, cert = "c"}, tags = {"a", "b"}}
        local over = {port = 8080, tls = {on = true}, tags = {"z"}}
        test.eq(tablex.merge(defaults, over), {port = 8080, tls = {on = true}, tags = {"z"}})
        test.eq(tablex.deep_merge(defaults, over), {port = 8080, tls = {on = true, cert = "c"}, tags = {"z"}})
        test.eq(tablex.merge({a = 1}, {b = 2}, {deep = true}), {a = 1, b = 2, deep = true}, "no hidden options")
        test.eq({defaults.port, defaults.tls.on}, {80, false}, "arguments unchanged")
        local merged = tablex.merge(defaults)
        test.ok(merged.tls ~= defaults.tls, "nested tables are copied")
    end)
end)

test.describe("lists", function()
    test("slice, reverse, flatten", function()
        test.eq(tablex.slice({1, 2, 3, 4}, 2, -2), {2, 3})
        test.eq(tablex.slice({1, 2, 3}, -2), {2, 3})
        test.eq(tablex.slice({1, 2, 3}, 3, 1), {})
        test.eq(tablex.reverse({1, 2, 3}), {3, 2, 1})
        test.eq(tablex.flatten({1, {2, {3, {4}}}}), {1, 2, 3, 4})
        test.eq(tablex.flatten({1, {2, {3, {4}}}}, 1), {1, 2, {3, {4}}})
    end)

    test("unique, zip, chunk, partition", function()
        test.eq(tablex.unique({3, 1, 3, 2, 1}), {3, 1, 2})
        test.eq(tablex.unique({{id = 1}, {id = 2}, {id = 1}}, "id"), {{id = 1}, {id = 2}})
        test.eq(tablex.zip({1, 2, 3}, {"a", "b"}), {{1, "a"}, {2, "b"}})
        test.eq(tablex.chunk({1, 2, 3, 4, 5}, 2), {{1, 2}, {3, 4}, {5}})
        test.eq({tablex.partition({1, 2, 3, 4}, function(x) return x > 2 end)}, {{3, 4}, {1, 2}})
        test.raises(function() tablex.chunk({1}, 0) end, "positive")
    end)

    test("group_by, index_by, count_by", function()
        local people = {{name = "a", city = "Lima"}, {name = "b", city = "Quito"}, {name = "c", city = "Lima"}}
        test.eq(tablex.group_by(people, "city"), {Lima = {people[1], people[3]}, Quito = {people[2]}})
        test.eq(tablex.index_by(people, "name").b, people[2])
        test.eq(tablex.count_by(people, function(p) return #p.city end), {[4] = 2, [5] = 1})
    end)

    test("sort_by is stable, by field or function, and returns a new list", function()
        local items = {}
        for i = 1, 200 do items[i] = {key = i % 3, order = i} end
        local sorted = tablex.sort_by(items, "key")
        for i = 2, #sorted do
            local a, b = sorted[i - 1], sorted[i]
            test.ok(a.key < b.key or (a.key == b.key and a.order < b.order), "stable at " .. i)
        end
        test.eq(items[1].order, 1, "the argument is unchanged")
        test.eq(tablex.sort_by({"bb", "a", "ccc"}, function(s) return #s end, {reverse = true}), {"ccc", "bb", "a"})
        test.eq(tablex.sort_by({}, "x"), {})
    end)
end)

test.describe("maps and paths", function()
    test("invert, pick, omit", function()
        test.eq(tablex.invert({a = 1, b = 2}), {[1] = "a", [2] = "b"})
        test.eq(tablex.pick({a = 1, b = 2, c = 3}, {"a", "c", "z"}), {a = 1, c = 3})
        test.eq(tablex.omit({a = 1, b = 2, c = 3}, {"b"}), {a = 1, c = 3})
    end)

    test("get and set by path", function()
        local t = {a = {b = {c = 1}}, list = {{x = "y"}}}
        test.eq(tablex.get(t, "a.b.c"), 1)
        test.eq(tablex.get(t, {"list", 1, "x"}), "y")
        test.eq(tablex.get(t, "a.z.c"), nil)
        tablex.set(t, "a.new.deep", 5)
        test.eq(t.a.new.deep, 5)
        tablex.set(t, {"list", 1, "x"}, "z")
        test.eq(t.list[1].x, "z")
        test.raises(function() tablex.set({a = 1}, "a.b", 2) end, "not a table")
    end)

    test("arguments are never changed; bad arguments raise", function()
        local t = frozen({1, 2, 3})
        tablex.map(t, function(x) return x end)
        test.raises(function() tablex.map(1, print) end, "table expected")
        test.raises(function() tablex.filter({}, 1) end, "function expected")
        test.ok(require("std.tablex") == tablex)
    end)
end)
