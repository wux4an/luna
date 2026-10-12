-- binaries.sh: skip (internal parts of @std.http; their binaries test them through the API)
-- @std.http's internal parts (docs/specs/std-http.md): cookies, dates,
-- negotiation, forms and multipart, tested directly.
local cookies = require("@std.http.internal.cookies")
local dates = require("@std.http.internal.dates")
local negotiate = require("@std.http.internal.negotiate")
local test = require("@std.test")

test.describe("dates", function()
    test("IMF-fixdate both ways", function()
        test.eq(dates.format(784111777), "Sun, 06 Nov 1994 08:49:37 GMT")
        test.eq(dates.parse("Sun, 06 Nov 1994 08:49:37 GMT"), 784111777)
        test.eq(dates.format(0), "Thu, 01 Jan 1970 00:00:00 GMT")
        test.eq(dates.parse(dates.format(4102444800)), 4102444800)
    end)

    test("the obsolete forms a recipient must accept (RFC 9110 §5.6.7)", function()
        test.eq(dates.parse("Sunday, 06-Nov-94 08:49:37 GMT"), 784111777)
        test.eq(dates.parse("Sun Nov  6 08:49:37 1994"), 784111777)
    end)

    test("anything else is nil", function()
        for _, text in ipairs({"", "yesterday", "Sun, 06 Nov 1994 08:49:37 UTC", "Sun, 31 Feb 1994 08:49:37 GMT",
                               "Sun, 06 Nov 1994 24:00:00 GMT", "Sun, 6 Nov 1994 08:49:37 GMT", "Mon, 06 Nov 1994 08:49:37 GMT x"}) do
            test.eq(dates.parse(text), nil, text)
        end
    end)
end)

test.describe("cookies", function()
    test("Cookie header: pairs, quotes dropped, the first of a repeated name", function()
        test.eq(cookies.parse('a=1; b="two"; a=3;c=;  d = 4'), {a = "1", b = "two", c = "", d = "4"})
        test.eq(cookies.parse(""), {})
        test.eq(cookies.parse("novalue; x=1"), {x = "1"})
    end)

    test("Set-Cookie with every attribute", function()
        test.eq(cookies.format("session", "abc", {path = "/", domain = "example.com", max_age = 3600, secure = true,
                                                  http_only = true, same_site = "lax", expires = 784111777}),
                "session=abc; Path=/; Domain=example.com; Expires=Sun, 06 Nov 1994 08:49:37 GMT; Max-Age=3600;"
                    .. " Secure; HttpOnly; SameSite=Lax")
        test.eq(cookies.format("a", ""), "a=")
        test.eq(cookies.format("p", "x", {secure = true, partitioned = true, same_site = "none"}),
                "p=x; Secure; SameSite=None; Partitioned")
    end)

    test("rules: prefixes, SameSite=None and Partitioned need Secure, names and values checked", function()
        test.raises(function() cookies.format("__Host-id", "x", {secure = true}) end, "__Host-")
        test.raises(function() cookies.format("__Host-id", "x", {secure = true, path = "/", domain = "a.b"}) end,
                    "__Host-")
        test.eq(cookies.format("__Host-id", "x", {secure = true, path = "/"}), "__Host-id=x; Path=/; Secure")
        test.raises(function() cookies.format("__Secure-id", "x") end, "__Secure-")
        test.raises(function() cookies.format("a", "x", {same_site = "none"}) end, "secure = true")
        test.raises(function() cookies.format("a", "x", {partitioned = true}) end, "secure = true")
        test.raises(function() cookies.format("a b", "x") end, "name")
        test.raises(function() cookies.format("a", "x;y") end, "value")
        test.raises(function() cookies.format("a", "x", {same_site = "loose"}) end, "same_site")
        test.raises(function() cookies.format("a", "x", {path = "/a;b"}) end, "path")
        test.raises(function() cookies.format("a", "x", {colour = 1}) end, "unknown option 'colour'")
    end)

    test("Set-Cookie parsed for a jar", function()
        local c = cookies.parse_set("id=a3f; Expires=Sun, 06 Nov 1994 08:49:37 GMT; Path=/docs; Secure; HttpOnly;"
                                    .. " SameSite=Strict; Max-Age=60; Domain=.Example.com; Partitioned; Odd=1")
        test.eq(c, {name = "id", value = "a3f", expires = 784111777, path = "/docs", secure = true, http_only = true,
                    same_site = "strict", max_age = 60, domain = "example.com", partitioned = true})
        test.eq(cookies.parse_set("=nameless"), nil)
        test.eq(cookies.parse_set("bad"), nil)
        test.eq(cookies.parse_set("a=b; Max-Age=soon").max_age, nil)
    end)
end)

test.describe("negotiation", function()
    test("Accept: q-values, specificity, wildcards, short names", function()
        local accept = "text/html;q=0.8, application/json, */*;q=0.1"
        test.eq(negotiate.media(accept, {"html", "json"}), "json")
        test.eq(negotiate.media(accept, {"html", "text/plain"}), "html")
        test.eq(negotiate.media("text/*, text/plain;q=0", {"text/plain", "text/csv"}), "text/csv")
        test.eq(negotiate.media("application/json", {"html"}), nil)
        test.eq(negotiate.media(nil, {"html", "json"}), "html")       -- no header: anything, the first offer
        test.eq(negotiate.media("", {"json"}), "json")
        test.eq(negotiate.media("text/html;level=1;q=0.5, text/html;q=0.9", {"html"}), "html")
    end)

    test("Accept-Encoding: identity unless refused", function()
        test.eq(negotiate.encoding("gzip;q=0.5, br", {"gzip", "br"}), "br")
        test.eq(negotiate.encoding("gzip", {"br"}), nil)
        test.eq(negotiate.encoding("*;q=0", {"gzip", "identity"}), nil)
        test.eq(negotiate.encoding("gzip;q=0, *", {"gzip", "zstd"}), "zstd")
        test.eq(negotiate.encoding(nil, {"gzip", "identity"}), "gzip")
    end)

    test("Accept-Language: prefixes (RFC 4647 basic filtering)", function()
        test.eq(negotiate.language("es-PA, es;q=0.9, en;q=0.5", {"en", "es"}), "es")
        test.eq(negotiate.language("es-PA", {"es", "en"}), nil)
        test.eq(negotiate.language("es", {"en", "es-MX"}), "es-MX")
        test.eq(negotiate.language("*", {"fr"}), "fr")
    end)

    test("Accept-Charset", function()
        test.eq(negotiate.charset("iso-8859-1;q=0.4, utf-8", {"ISO-8859-1", "UTF-8"}), "UTF-8")
    end)

    test("malformed q-values count as 0; long headers are cut", function()
        test.eq(negotiate.media("text/html;q=x, application/json;q=0.2", {"html", "json"}), "json")
        test.eq(negotiate.media(("x/y, "):rep(10000) .. "application/json", {"json"}), nil)
    end)
end)
