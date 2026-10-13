-- binaries.sh: skip (an internal part of @std.http; the server's tests run it as a binary)
-- @std.http's router (docs/specs/std-http.md, "Server: applications and
-- routes"): every path form, constraints, precedence, 404/405, names and
-- URLs, domains.
local router = require("@std.http.internal.router")
local test = require("@std.test")

-- A router with `routes` ({method, path}): match(method, path, host) gives
-- the matched route's path and its params, or nil and the allowed methods.
local function make(routes, opts)
    local r = router.new(opts)
    for _, route in ipairs(routes) do
        local added = r:add(route[1], route[2], {route[3] or route[2]})
        if route.name then added.name = route.name r:named(added) end
    end
    return r
end

local function match(r, method, path, host)
    local route, params = r:match(method, path, host)
    if not route then return nil, params end
    return route.handlers[1], params
end

test.describe("paths", function()
    test("static, parameters, optional, greedy", function()
        local r = make({{"GET", "/"}, {"GET", "/users"}, {"GET", "/users/:id"}, {"GET", "/opt/:name?"},
                        {"GET", "/files/*"}, {"GET", "/docs/+"}})
        test.eq({match(r, "GET", "/")}, {"/", {}})
        test.eq({match(r, "GET", "/users")}, {"/users", {}})
        test.eq({match(r, "GET", "/users/42")}, {"/users/:id", {id = "42"}})
        test.eq({match(r, "GET", "/opt")}, {"/opt/:name?", {}})
        test.eq({match(r, "GET", "/opt/ana")}, {"/opt/:name?", {name = "ana"}})
        test.eq({match(r, "GET", "/files")}, {"/files/*", {["*"] = ""}})
        test.eq({match(r, "GET", "/files/a/b.txt")}, {"/files/*", {["*"] = "a/b.txt"}})
        test.eq(match(r, "GET", "/docs"), nil)
        test.eq({match(r, "GET", "/docs/x/y")}, {"/docs/+", {["+"] = "x/y"}})
    end)

    test("several parameters in one segment", function()
        local r = make({{"GET", "/flights/:from-:to"}, {"GET", "/plants/:genus.:species"}})
        test.eq(select(2, match(r, "GET", "/flights/LAX-SFO")), {from = "LAX", to = "SFO"})
        test.eq(select(2, match(r, "GET", "/plants/prunus.persica")), {genus = "prunus", species = "persica"})
        test.eq(match(r, "GET", "/flights/LAX"), nil)
    end)

    test("values are percent-decoded after the path is split", function()
        local r = make({{"GET", "/users/:name/x"}})
        test.eq(select(2, match(r, "GET", "/users/a%2Fb%20c/x")), {name = "a/b c"})
    end)

    test("precedence: static, then parameters, then wildcards, whatever the order of adding", function()
        local r = make({{"GET", "/a/*"}, {"GET", "/a/:x"}, {"GET", "/a/new"}})
        test.eq(match(r, "GET", "/a/new"), "/a/new")
        test.eq(match(r, "GET", "/a/old"), "/a/:x")
        test.eq(match(r, "GET", "/a/old/deep"), "/a/*")
    end)

    test("backtracking: a static branch that fails falls back to a parameter", function()
        local r = make({{"GET", "/a/b/c"}, {"GET", "/a/:x/d"}})
        test.eq({match(r, "GET", "/a/b/d")}, {"/a/:x/d", {x = "b"}})
    end)

    test("trailing slash and case: lenient by default, strict when asked", function()
        local r = make({{"GET", "/About/us"}})
        test.eq(match(r, "GET", "/about/us/"), "/About/us")
        local strict = make({{"GET", "/About/us"}}, {strict_routing = true, case_sensitive = true})
        test.eq(match(strict, "GET", "/about/us"), nil)
        test.eq(match(strict, "GET", "/About/us/"), nil)
        test.eq(match(strict, "GET", "/About/us"), "/About/us")
    end)

    test("malformed patterns raise", function()
        local r = router.new()
        for _, bad in ipairs({"no-slash", "/a/:", "/a/:x<nope>", "/a/:x<int", "/a/:x/:x", "/a/:x<range(1)>"}) do
            test.raises(function() r:add("GET", bad, {}) end, "route", bad)
        end
    end)
end)

test.describe("constraints", function()
    local function only(pattern, good, bad)
        local r = make({{"GET", pattern}})
        for _, path in ipairs(good) do test.eq(match(r, "GET", path), pattern, path) end
        for _, path in ipairs(bad) do test.eq(match(r, "GET", path), nil, path) end
    end

    test("int, float, bool, alpha, uuid", function()
        only("/n/:v<int>", {"/n/42", "/n/-7"}, {"/n/4.2", "/n/x", "/n/"})
        only("/f/:v<float>", {"/f/4.2", "/f/-1", "/f/3"}, {"/f/x", "/f/1e999x"})
        only("/b/:v<bool>", {"/b/true", "/b/false"}, {"/b/yes", "/b/1"})
        only("/a/:v<alpha>", {"/a/abc"}, {"/a/ab1"})
        only("/u/:v<uuid>", {"/u/123e4567-e89b-12d3-a456-426614174000"}, {"/u/123e4567"})
    end)

    test("lengths and ranges, several at once", function()
        only("/c/:v<len(6);alpha>", {"/c/abcdef"}, {"/c/abcde", "/c/abcde1"})
        only("/m/:v<minlen(2);maxlen(3)>", {"/m/ab", "/m/abc"}, {"/m/a", "/m/abcd"})
        only("/r/:v<range(18,120)>", {"/r/18", "/r/120"}, {"/r/17", "/r/121", "/r/x"})
        only("/x/:v<min(5)>", {"/x/5"}, {"/x/4"})
        only("/y/:v<max(5)>", {"/y/5"}, {"/y/6"})
    end)

    test("datetime and Lua patterns; regex needs @std.regex loaded", function()
        only("/d/:v<datetime(%Y-%m-%d)>", {"/d/2026-10-12", "/d/2024-02-29"},
             {"/d/2026-13-01", "/d/2025-02-29", "/d/2026-1-1", "/d/x"})
        only("/p/:v<pattern(^[a-z-]+$)>", {"/p/a-b"}, {"/p/A"})
        if package.loaded["@std.regex"] == nil then
            test.raises(function() router.new():add("GET", "/t/:v<regex(^a$)>", {}) end, "@std.regex")
        end
    end)

    test("a constraint that fails makes the next route match", function()
        local r = make({{"GET", "/users/:id<int>"}, {"GET", "/users/:name"}})
        test.eq(match(r, "GET", "/users/7"), "/users/:id<int>")
        test.eq(match(r, "GET", "/users/ana"), "/users/:name")
    end)

    test("constraints of one's own", function()
        local r = router.new()
        r:constraint("even", function(value) return tonumber(value) and tonumber(value) % 2 == 0 end)
        r:constraint("prefix", function(value, arg) return value:sub(1, #arg) == arg end)
        r:add("GET", "/e/:v<even>", {"e"})
        r:add("GET", "/p/:v<prefix(ab)>", {"p"})
        test.eq({match(r, "GET", "/e/4"), match(r, "GET", "/e/3")}, {"e", nil})
        test.eq({match(r, "GET", "/p/abc"), match(r, "GET", "/p/xbc")}, {"p", nil})
    end)
end)

test.describe("methods", function()
    test("405 with what is allowed; HEAD answers GET routes; all", function()
        local r = make({{"GET", "/x"}, {"POST", "/x"}, {"ALL", "/any"}})
        local route, allowed = match(r, "DELETE", "/x")
        test.eq({route, allowed}, {nil, {"GET", "HEAD", "POST"}})
        test.eq(match(r, "HEAD", "/x"), "/x")
        test.eq(match(r, "PATCH", "/any"), "/any")
        test.eq({match(r, "GET", "/missing")}, {nil, nil})
    end)

    test("a HEAD route of its own wins over GET", function()
        local r = make({{"GET", "/x", "get"}, {"HEAD", "/x", "head"}})
        test.eq(match(r, "HEAD", "/x"), "head")
    end)
end)

test.describe("names and URLs", function()
    test("url_for: parameters encoded and checked, optional ones dropped, the query", function()
        local r = make({{"GET", "/users/:id<int>/posts/:post", name = "post"}, {"GET", "/opt/:a?", name = "opt"},
                        {"GET", "/files/*", name = "files"}})
        test.eq(r:url_for("post", {id = 7, post = "hello world"}, {query = {ref = "rss"}}),
                "/users/7/posts/hello%20world?ref=rss")
        test.eq(r:url_for("opt", {}), "/opt")
        test.eq(r:url_for("files", {["*"] = "a b/c.txt"}), "/files/a%20b/c.txt")
        test.raises(function() r:url_for("post", {id = "x", post = "p"}) end, "int")
        test.raises(function() r:url_for("post", {id = 7}) end, "post")
        test.raises(function() r:url_for("nope", {}) end, "no route named")
    end)
end)

test.describe("domains", function()
    test("routes for hosts that match, with their parameters; the rest as usual", function()
        local r = router.new()
        local tenant = r:domain(":tenant.example.com")
        r:add("GET", "/", {"site"})
        r:add("GET", "/", {"tenant"}, tenant)
        local route, params, domain = r:match("GET", "/", "acme.example.com:8080")
        test.eq({route.handlers[1], domain}, {"tenant", {tenant = "acme"}})
        test.eq(match(r, "GET", "/", "example.com"), "site")
        test.eq(match(r, "GET", "/", "a.b.example.com"), "site")
        test.eq(params, {})
    end)
end)

test.describe("generated routes", function()
    test("many static and parameter routes: each path finds its own", function()
        local rng = 12345
        local function random(n)
            rng = rng * 16807 % 2147483647   -- exact in a double
            return rng % n + 1
        end
        local words = {"a", "b", "users", "posts", "x1", "files", "api", "v2"}
        local r = router.new({case_sensitive = true})
        local cases = {}
        for i = 1, 300 do
            local segs, path, params = {}, {}, {}
            for k = 1, random(4) do
                if random(3) == 1 then
                    segs[k] = ":p" .. k
                    path[k] = "v" .. i .. "_" .. k
                    params["p" .. k] = path[k]
                else
                    segs[k] = words[random(#words)]
                    path[k] = segs[k]
                end
            end
            local pattern = "/" .. table.concat(segs, "/")
            if pcall(r.add, r, "GET", pattern, {pattern}) then
                cases[#cases + 1] = {pattern, "/" .. table.concat(path, "/"), params}
            end
        end
        for _, case in ipairs(cases) do
            local route, params = r:match("GET", case[2])
            assert(route, case[2])
            -- A static route added for the same path wins over parameters:
            -- then the path must equal the matched pattern.
            if route.path ~= case[1] then
                assert(not route.path:find(":", 1, true) or #route.path <= #case[1], route.path .. " for " .. case[2])
            else
                test.eq(params, case[3], case[2])
            end
        end
        assert(#cases > 100)
    end)
end)

test.describe("static routes", function()
    test("found at once, and gone when removed; other methods still reach parameters", function()
        local r = make({{"GET", "/a/new"}, {"POST", "/a/:x"}, {"GET", "/About/"}})
        test.eq(match(r, "GET", "/a/new"), "/a/new")
        test.eq({match(r, "POST", "/a/new")}, {"/a/:x", {x = "new"}})
        test.eq(match(r, "GET", "/about"), "/About/")
        r:remove("/a/new")
        test.eq(match(r, "GET", "/a/new"), nil)
    end)
end)
