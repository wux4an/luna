-- @std.url (docs/specs/std-url.md): the web-platform-tests' URL cases
-- (build/testdata/url, pinned in scripts/deps.lock), punycode, and the API.
local fs = require("@std.fs")
local json = require("@std.json")
local test = require("@std.test")
local url = require("@std.url")

local DATA = "build/testdata/url/"

-- Cases that need the whole UTS #46 (IDNA) mapping, not included
-- (docs/specs/std-url.md): their inputs, and why.
local IDNA = {}
for _, input in ipairs({
    -- Mathematical bold letters, mapped to ASCII by NFKC (not in @std.utf8).
    "file://loC\240\157\144\128\240\157\144\139\240\157\144\135\240\157\144\168\240\157\144\172\240\157\144\173/usr/bin",
}) do IDNA[input] = true end

local function search(value) return (value == nil or value == "") and "" or "?" .. value end
local function hash(value) return (value == nil or value == "") and "" or "#" .. value end

test.describe("urltestdata.json", function()
    local cases = assert(json.decode(assert(fs.read(DATA .. "url/tests/urltestdata.json"))))
    local failures, ran = {}, 0
    for _, case in ipairs(cases) do
        if type(case) == "table" and not IDNA[case.input] then
            ran = ran + 1
            local base = case.base ~= json.null and case.base or nil
            local u = url.parse(case.input, base)
            local got
            if u then
                got = {href = u.href, protocol = u.scheme .. ":", username = u.username, password = u.password,
                       host = u.host or "", hostname = u.hostname or "", port = u.port and tostring(u.port) or "",
                       pathname = u.path, search = search(u.query), hash = hash(u.fragment), origin = u.origin}
            end
            local ok
            if case.failure then
                ok = u == nil
            else
                ok = u ~= nil
                if ok then
                    for _, field in ipairs({"href", "protocol", "username", "password", "host", "hostname", "port",
                                            "pathname", "search", "hash"}) do
                        if got[field] ~= case[field] then ok = false end
                    end
                    if case.origin and got.origin ~= case.origin then ok = false end
                end
            end
            if not ok then
                failures[#failures + 1] = ("%q (base %q): want %s, got %s"):format(case.input, tostring(base),
                    case.failure and "failure" or case.href, u and u.href or "failure")
            end
        end
    end
    test("every case but the IDNA mapping ones (" .. ran .. ")", function()
        assert(#failures == 0, #failures .. " failed:\n" .. table.concat(failures, "\n"))
    end)
end)

test("punycode (RFC 3492's samples)", function()
    local cases = assert(json.decode(assert(fs.read(DATA .. "idna/tests/punycode_tests.json"))))
    for _, case in ipairs(cases) do
        test.eq({case.decoded, url.punycode_encode(case.decoded)}, {case.decoded, case.encoded})
        test.eq({case.encoded, url.punycode_decode(case.encoded)}, {case.encoded, case.decoded})
    end
end)

test.describe("the API", function()
    test("parts and tostring", function()
        local u = assert(url.parse("HTTPS://ana:pw@Example.COM:443/a/./b/../c?x=1#top"))
        test.eq({u.href, u.scheme, u.username, u.password, u.hostname, u.port, u.host, u.path, u.query, u.fragment,
                 u.origin, tostring(u)},
                {"https://ana:pw@example.com/a/c?x=1#top", "https", "ana", "pw", "example.com", nil, "example.com",
                 "/a/c", "x=1", "top", "https://example.com", "https://ana:pw@example.com/a/c?x=1#top"})
        local v = assert(url.parse("http://[::1]:8080/"))
        test.eq({v.hostname, v.port, v.host}, {"[::1]", 8080, "[::1]:8080"})
        test.eq({url.parse("https://x/")  .query, url.parse("https://x/?").query}, {nil, ""})
        test.eq({url.parse("nope")}, {nil, 'url.parse: "nope" is not a URL', "invalid"})
        test.raises(function() url.parse(1) end, "string expected")
    end)

    test("relative references", function()
        test.eq(url.parse("../d?y", "https://example.com/a/b/c").href, "https://example.com/a/d?y")
        test.eq(url.resolve("https://example.com/a/b", "../x"), "https://example.com/x")
        test.eq(url.resolve(assert(url.parse("https://example.com/a/")), "//other.org/p"), "https://other.org/p")
        test.eq(select(3, url.resolve("not a base", "x")), "invalid")
    end)

    test("build round-trips through parse", function()
        local href = url.build({scheme = "https", hostname = "example.com", path = "/a b", query = {q = "lua"}})
        test.eq(href, "https://example.com/a%20b?q=lua")
        test.eq(url.parse(href).href, href)
        test.eq(url.build({scheme = "http", hostname = "::1", port = 8080, path = "x", username = "a b",
                           password = "p@ss", fragment = "f"}),
                "http://a%20b:p%40ss@[::1]:8080/x#f")
        test.eq(select(3, url.build({scheme = "http", hostname = "a b"})), "invalid")
    end)

    test("query strings", function()
        test.eq(url.query.parse("a=1&b=2&a=3"), {a = {"1", "3"}, b = "2"})
        test.eq(url.query.pairs("?a=1&b=&c&a=x+y%21"), {{"a", "1"}, {"b", ""}, {"c", ""}, {"a", "x y!"}})
        test.eq(url.query.encode({q = "a b", tag = {"x", "y"}, n = 1}), "n=1&q=a+b&tag=x&tag=y")
        test.eq(url.query.encode({{"z", "1"}, {"a", "&="}}), "z=1&a=%26%3D")
    end)

    test("components", function()
        test.eq({url.encode("a b/c?é"), url.decode("a%20b%2fc%zz")}, {"a%20b%2Fc%3F%C3%A9", "a b/c%zz"})
    end)
end)

test.describe("found by review", function()
    test("invalid UTF-8 is U+FFFD: it never moves the host", function()
        test.eq(url.parse("http://good.com/\128@evil.com/").hostname, "good.com")
        test.eq(url.parse("http://good.com?\128@evil.com/").hostname, "good.com")
        test.eq(url.parse("http://evil.com\192@good.com/").username, "evil.com%EF%BF%BD")
        test.eq(select(3, url.parse("http://exa\255mple.com/")), "invalid")
        -- An overlong "/" is three errors, three U+FFFD (the Encoding Standard).
        local three = ("%EF%BF%BD"):rep(3)
        test.eq(url.parse("http://a/b\224\128\175..\224\128\175c").path, "/b" .. three .. ".." .. three .. "c")
    end)

    test("truncated UTF-8 is an error result, never a raise", function()
        for _, s in ipairs({"http://a/\195", "http://a/?\227\129", "http://a/#\195", "foo://\195/"}) do
            local ok = pcall(url.parse, s)
            test.eq({s, ok}, {s, true})
        end
    end)

    test("long components cost linear time", function()
        -- The time of 4N against N: about 4 when linear, 16 when quadratic,
        -- whatever the machine's speed (qemu included).
        local function time_of(n)
            local started = os.clock()
            local big = ("a"):rep(n)
            assert(url.parse("data:" .. big))
            assert(url.parse("http://x/#" .. big))
            assert(url.parse("http://" .. big .. "@x/"))
            return os.clock() - started
        end
        local ratio = time_of(400 * 1024) / time_of(100 * 1024)
        assert(ratio < 8, ratio)
        test.eq(select(3, url.parse("http://" .. ("\228\184\128"):rep(4000) .. ".com/")), "invalid")
    end)

    test("hosts UTS #46 maps that this module cannot map are refused, not guessed", function()
        for _, s in ipairs({"http://0.0.0.\194\185/", "http://127.0.0.\226\145\160/", "http://loca\226\132\147host/",
                            "http://evil\239\185\146com/", "http://a\226\128\141b.com/", "http://xn--ib9b/",
                            "http://xn--abc-/"}) do
            test.eq({s, select(3, url.parse(s))}, {s, "invalid"})
        end
    end)

    test("build never lets a part change the host", function()
        test.eq(select(3, url.build({scheme = "https", hostname = "good.com@evil.com", path = "/x"})), "invalid")
        test.raises(function() url.build({scheme = "https", hostname = "good.com", port = "443@evil.com"}) end, "port")
        test.eq(select(3, url.build({scheme = "https", path = "/evil.com/x"})), "invalid")
        test.eq(select(3, url.build({scheme = "foo", path = "//evil/x"})), "invalid")
        test.eq(url.build({scheme = "https", hostname = "a", path = "/100%41/%2e%2e/b\\c"}), "https://a/100%2541/%252e%252e/b%5Cc")
        test.raises(function() url.build({scheme = "https", username = "u", path = "/x"}) end, "hostname")
    end)

    test("encode works on bytes", function()
        local bytes = "\255\0\128a"
        test.eq({url.encode(bytes), url.decode(url.encode(bytes))}, {"%FF%00%80a", bytes})
        test.eq(url.query.encode({k = "\254\255"}), "k=%FE%FF")
    end)

    test("query.encode: numeric keys, and values that are not strings", function()
        test.eq(url.query.encode({[1] = "a", [2] = "b"}), "1=a&2=b")
        test.eq(url.query.encode({[5] = "x", y = "z"}), "5=x&y=z")
        test.raises(function() url.query.encode({{"a"}}) end, "value")
        test.raises(function() url.query.encode({{"a", {}}}) end, "value")
        test.raises(function() url.query.encode({{"a", "1"}, b = "2"}) end, "pairs")
    end)

    test("resolve names its own arguments", function()
        test.raises(function() url.resolve("http://a/", 5) end, "#2 to 'resolve'")
    end)
end)
