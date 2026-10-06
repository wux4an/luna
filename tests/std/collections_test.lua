-- @std.collections (docs/specs/std-collections.md).
local collections = require("@std.collections")
local test = require("@std.test")

local Set, OrderedMap, Deque = collections.Set, collections.OrderedMap, collections.Deque
local Heap, LRUCache, Counter = collections.Heap, collections.LRUCache, collections.Counter

local function list(it)
    local out = {}
    for x in it do out[#out + 1] = x end
    return out
end

test.describe("Set", function()
    test("add, remove, has, insertion order", function()
        local s = Set({"b", "a", "b", "c"})
        test.eq({s:len(), s:to_list()}, {3, {"b", "a", "c"}})
        test.ok(s:has("a") and not s:has("z") and not s:has(nil))
        test.eq({s:remove("a"), s:remove("a")}, {true, false})
        s:add("a"):add("d")
        test.eq(s:to_list(), {"b", "c", "a", "d"})
        test.raises(function() s:add(nil) end, "cannot be nil")
        test.raises(function() s:add(0 / 0) end, "cannot be NaN")
    end)

    test("operations", function()
        local a, b = Set({1, 2, 3}), Set({3, 4})
        test.eq(a:union(b):to_list(), {1, 2, 3, 4})
        test.eq(a:intersection(b):to_list(), {3})
        test.eq(a:difference(b):to_list(), {1, 2})
        test.eq(a:symmetric_difference(b):to_list(), {1, 2, 4})
        test.ok(Set({1}):is_subset(a) and a:is_superset(Set({2, 3})) and not a:is_subset(b))
        test.ok(Set({1, 2}) == Set({2, 1}) and Set({1}) ~= Set({2}))
        test.eq(tostring(Set({1, "x"})), 'Set{1, "x"}')
    end)
end)

test.describe("OrderedMap", function()
    test("set, get, delete, order, move_to_end", function()
        local m = OrderedMap():set("b", 2):set("a", 1):set("c", 3)
        test.eq(list(m:keys()), {"b", "a", "c"})
        test.eq({m:get("a"), m:get("z", "default"), m:len()}, {1, "default", 3})
        m:set("b", 20)
        test.eq(list(m:keys()), {"b", "a", "c"}, "updating keeps the place")
        test.eq(m:delete("a"), 1)
        m:move_to_end("b")
        test.eq(list(m:keys()), {"c", "b"})
        m:move_to_end("b", false)
        test.eq({list(m:keys()), {m:first()}, {m:last()}}, {{"b", "c"}, {"b", 20}, {"c", 3}})
        m:set("c", nil)
        test.eq(m:len(), 1, "setting nil deletes")
        local seen = {}
        for k, v in m:pairs() do seen[#seen + 1] = k .. "=" .. v end
        test.eq(seen, {"b=20"})
        test.eq(OrderedMap():set("f", false):get("f", "x"), false)
    end)
end)

test.describe("Deque", function()
    test("both ends", function()
        local d = Deque({2, 3})
        d:push_front(1):push_back(4)
        test.eq({list(d:values()), d:len(), d:peek_front(), d:peek_back()}, {{1, 2, 3, 4}, 4, 1, 4})
        test.eq({d:pop_front(), d:pop_back(), d:pop_back(), d:pop_back(), d:pop_back()}, {1, 4, 3, 2, nil})
        test.eq({d:len(), d:pop_front(), d:peek_back()}, {0, nil, nil})
        d:push_back("x")
        d:clear()
        test.eq(d:len(), 0)
    end)
end)

test.describe("Heap", function()
    test("pops in order against a sorted list", function()
        local h, values = Heap(), {}
        local seed = 3
        for i = 1, 500 do
            seed = (seed * 1103515245 + 12345) % 2147483648
            values[i] = seed % 1000
            h:push(values[i])
        end
        table.sort(values)
        local popped = {}
        while h:len() > 0 do popped[#popped + 1] = h:pop() end
        test.eq(popped, values)
        test.eq({h:pop(), h:peek()}, {nil, nil})
    end)

    test("a comparator", function()
        local tasks = Heap(function(a, b) return a.priority > b.priority end)
        tasks:push({priority = 1, name = "low"}):push({priority = 5, name = "high"}):push({priority = 3, name = "mid"})
        test.eq({tasks:peek().name, tasks:pop().name, tasks:pop().name}, {"high", "high", "mid"})
    end)
end)

test.describe("LRUCache", function()
    test("eviction order and on_evict", function()
        local evicted = {}
        local cache = LRUCache(2, {on_evict = function(k, v) evicted[#evicted + 1] = k .. v end})
        cache:set("a", 1):set("b", 2)
        test.eq(cache:get("a"), 1) -- a is now the most recent
        cache:set("c", 3)
        test.eq({cache:has("b"), cache:has("a"), cache:has("c")}, {false, true, true})
        test.eq(evicted, {"b2"})
        test.eq(cache:peek("a"), 1)
        cache:set("d", 4) -- peek does not touch recency: a (older than c) goes
        test.eq(list(cache:keys()), {"c", "d"})
        test.eq({cache:delete("c"), cache:len()}, {3, 1})
        test.raises(function() LRUCache(0) end, "positive integer")
    end)
end)

test.describe("Counter", function()
    test("counts, most_common with ties in first-seen order, arithmetic", function()
        local words = Counter({"b", "a", "b", "c", "a", "d"})
        test.eq({words:count("a"), words:count("z"), words:total(), words:len()}, {2, 0, 6, 4})
        test.eq(words:most_common(), {{"b", 2}, {"a", 2}, {"c", 1}, {"d", 1}})
        test.eq(words:most_common(1), {{"b", 2}})
        words:add("c", 5):subtract("d")
        test.eq({words:count("c"), words:count("d")}, {6, 0})
        local sum = Counter({"x", "y"}) + Counter({"x"})
        test.eq(sum:most_common(), {{"x", 2}, {"y", 1}})
        local diff = Counter({"x", "x", "y"}) - Counter({"x", "y", "y"})
        test.eq(diff:most_common(), {{"x", 1}})
    end)
end)

test("DefaultTable", function()
    local groups = collections.DefaultTable(function() return {} end)
    table.insert(groups.lua, "a.lua")
    table.insert(groups.lua, "b.lua")
    test.eq(groups.lua, {"a.lua", "b.lua"})
    test.eq(rawget(groups, "c"), nil)
    test.raises(function() collections.DefaultTable(1) end, "function expected")
end)

test("operations stay O(1) / O(log n): linear growth", function()
    local function time(n)
        local start = os.clock()
        local s, d, h, c = Set(), Deque(), Heap(), LRUCache(100)
        for i = 1, n do
            s:add(i); d:push_back(i); h:push(n - i); c:set(i, i)
        end
        for i = 1, n do
            s:remove(i); d:pop_front(); h:pop()
        end
        return os.clock() - start
    end
    time(10000)
    local small, large = time(10000), time(100000)
    test.ok(large < small * 30 + 0.05, ("10^4: %.3f s, 10^5: %.3f s"):format(small, large))
end)

test("the alias", function()
    test.ok(require("std.collections") == collections)
end)
