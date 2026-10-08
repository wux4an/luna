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
    -- An xn-- label that decodes to compatibility characters (enclosed CJK):
    -- invalid only for a validator that knows they have a mapping.
    "http://a.b.c.xn--pokxncvks", "http://10.0.0.xn--pokxncvks", "http://a.b.c.XN--pokxncvks",
    "http://a.b.c.Xn--pokxncvks", "http://10.0.0.XN--pokxncvks", "http://10.0.0.xN--pokxncvks",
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
