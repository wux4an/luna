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

local form = require("@std.http.internal.form")
local multipart = require("@std.http.internal.multipart")
local fs = require("@std.fs")

test.describe("urlencoded forms", function()
    test("both ways: + is a space, repeated names are lists", function()
        test.eq(assert(form.parse("name=Ana+Mar%C3%ADa&tag=a&tag=b&empty=")),
                {name = "Ana María", tag = {"a", "b"}, empty = ""})
        test.eq(form.encode({q = "a b", tag = {"x", "y"}}), "q=a+b&tag=x&tag=y")
    end)

    test("at most max_fields fields", function()
        local _, message, code = form.parse(("a=1&"):rep(1001), {max_fields = 1000})
        test.eq(code, "too_long")
        assert(message:find("1000", 1, true), message)
    end)
end)

-- A multipart body as browsers send it.
local BOUNDARY = "----luna7MA4YWxk"
local function body(parts)
    local out = {}
    for _, p in ipairs(parts) do
        out[#out + 1] = "--" .. BOUNDARY .. "\r\n" .. p .. "\r\n"
    end
    return table.concat(out) .. "--" .. BOUNDARY .. "--\r\n"
end

local SAMPLE = body({
    'Content-Disposition: form-data; name="title"\r\n\r\nHello\r\nworld',
    'Content-Disposition: form-data; name="tag"\r\n\r\na',
    'Content-Disposition: form-data; name="tag"\r\n\r\nb',
    'Content-Disposition: form-data; name="avatar"; filename="me.png"\r\nContent-Type: image/png\r\n\r\n\137PNG\r\n--not the boundary',
    'Content-Disposition: form-data; name="empty"; filename=""\r\nContent-Type: application/octet-stream\r\n\r\n',
})

-- Feeds `data` in pieces of `size`: the result of finish, or nil, message, code.
local function parse(data, size, opts)
    local parser = multipart.parser(BOUNDARY, opts)
    for i = 1, #data, size do
        local ok, message, code = parser:feed(data:sub(i, i + size - 1))
        if not ok then return nil, message, code end
    end
    return parser:finish()
end

test.describe("multipart", function()
    test("fields and files, in pieces of every size", function()
        for _, size in ipairs({1, 2, 7, 64, #SAMPLE}) do
            local result = assert(parse(SAMPLE, size))
            test.eq(result.fields, {title = "Hello\r\nworld", tag = {"a", "b"}}, "pieces of " .. size)
            local avatar = result.files.avatar[1]
            test.eq({avatar.filename, avatar.type, avatar.size, avatar:read()},
                    {"me.png", "image/png", 24, "\137PNG\r\n--not the boundary"}, "pieces of " .. size)
            test.eq(result.files.empty[1].size, 0)
            result:cleanup()
        end
    end)

    test("a file past the memory limit goes to disk; save and cleanup", function()
        local big = ("x"):rep(3000)
        local data = body({'Content-Disposition: form-data; name="f"; filename="big.txt"\r\n\r\n' .. big})
        local result = assert(parse(data, 500, {memory = 1024}))
        local file = result.files.f[1]
        assert(file.path, "the file went to disk")
        test.eq({file.size, file:read()}, {3000, big})
        local dir = assert(fs.temp_dir())
        assert(file:save(dir .. "/saved.txt"))
        test.eq(fs.read(dir .. "/saved.txt"), big)
        local path = file.path
        result:cleanup()
        test.eq(fs.exists(path), false)
        fs.remove(dir, {recursive = true})
    end)

    test("limits: files, a file's bytes, a field's bytes, fields, headers", function()
        local three = body({
            'Content-Disposition: form-data; name="a"; filename="1"\r\n\r\n1',
            'Content-Disposition: form-data; name="a"; filename="2"\r\n\r\n2',
            'Content-Disposition: form-data; name="a"; filename="3"\r\n\r\n3',
        })
        test.eq(select(3, parse(three, 5, {files = 2})), "too_long")
        local large = body({'Content-Disposition: form-data; name="f"; filename="x"\r\n\r\n' .. ("x"):rep(100)})
        test.eq(select(3, parse(large, 7, {file_bytes = 99})), "too_long")
        test.eq(select(3, parse(body({'Content-Disposition: form-data; name="f"\r\n\r\n' .. ("x"):rep(100)}), 7,
                                {field_bytes = 99})), "too_long")
        test.eq(select(3, parse(body({'Content-Disposition: form-data; name="a"\r\n\r\n1',
                                      'Content-Disposition: form-data; name="b"\r\n\r\n2'}), 3, {fields = 1})),
                "too_long")
        test.eq(select(3, parse(body({"X-Long: " .. ("h"):rep(9000) .. '\r\nContent-Disposition: form-data; name="a"\r\n\r\n1'}),
                                100)), "too_long")
    end)

    test("malformed bodies are invalid", function()
        local cases = {
            {"no closing delimiter", "--" .. BOUNDARY .. '\r\nContent-Disposition: form-data; name="a"\r\n\r\n1'},
            {"no disposition", body({"Content-Type: text/plain\r\n\r\n1"})},
            {"no name", body({"Content-Disposition: form-data\r\n\r\n1"})},
            {"not form-data", body({'Content-Disposition: attachment; name="a"\r\n\r\n1'})},
            {"no blank line", "--" .. BOUNDARY .. '\r\nContent-Disposition: form-data; name="a"\r\n--' .. BOUNDARY .. "--\r\n"},
            {"garbage first", "hello"},
        }
        for _, case in ipairs(cases) do
            test.eq(select(3, parse(case[2], 3)), "invalid", case[1])
        end
    end)

    test("a preamble and an epilogue are ignored; filename* and quotes", function()
        local data = "preamble\r\n" .. body({
            'Content-Disposition: form-data; name="f"; filename="a \\"b\\".txt"\r\n\r\nx',
            "Content-Disposition: form-data; name=\"g\"; filename*=UTF-8''r%C3%A9sum%C3%A9.pdf\r\n\r\ny",
        }) .. "epilogue"
        local result = assert(parse(data, 4))
        test.eq({result.files.f[1].filename, result.files.g[1].filename}, {'a "b".txt', "résumé.pdf"})
        result:cleanup()
    end)

    test("the boundary from Content-Type", function()
        test.eq(multipart.boundary('multipart/form-data; boundary="' .. BOUNDARY .. '"'), BOUNDARY)
        test.eq(multipart.boundary("multipart/form-data; boundary=abc"), "abc")
        test.eq(multipart.boundary("multipart/form-data"), nil)
        test.eq(multipart.boundary("multipart/form-data; boundary=" .. ("x"):rep(71)), nil)
        test.eq(multipart.boundary("text/plain; boundary=abc"), nil)
    end)

    test("built for a client: fields, files from strings and paths, read back", function()
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/a.txt", "from disk"))
        local content_type, pieces = multipart.build({
            title = "Hello", tags = {"a", "b"},
            note = {filename = "n.txt", content = "inline", type = "text/plain"},
            doc = {path = dir .. "/a.txt"},
        })
        local boundary = multipart.boundary(content_type)
        assert(boundary)
        local out = {}
        for _, piece in ipairs(pieces) do
            if type(piece) == "function" then
                for chunk in piece do out[#out + 1] = chunk end
            else
                out[#out + 1] = piece
            end
        end
        local parser = multipart.parser(boundary)
        assert(parser:feed(table.concat(out)))
        local result = assert(parser:finish())
        test.eq(result.fields, {title = "Hello", tags = {"a", "b"}})
        test.eq({result.files.note[1]:read(), result.files.note[1].type, result.files.doc[1]:read(),
                 result.files.doc[1].filename, result.files.doc[1].type},
                {"inline", "text/plain", "from disk", "a.txt", "text/plain"})
        result:cleanup()
        fs.remove(dir, {recursive = true})
    end)
end)

local psl = require("@std.http.internal.psl")

test.describe("public suffixes", function()
    test("the list's own cases (build/testdata/psl/test_psl.txt)", function()
        local count = 0
        for line in io.lines("build/testdata/psl/test_psl.txt") do
            local host, expected = line:match("^checkPublicSuffix%(([^,]+), ([^)]+)%);")
            if host then
                host = host:match("^'(.*)'$")
                expected = expected:match("^'(.*)'$")
                if host then
                    test.eq(psl.registrable(host), expected, host)
                    count = count + 1
                end
            end
        end
        assert(count > 70, count)
    end)

    test("is_public", function()
        test.eq({psl.is_public("com"), psl.is_public("co.uk"), psl.is_public("example.com"), psl.is_public("github.io")},
                {true, true, false, true})
    end)
end)

test.describe("multipart, found by review", function()
    test("transport padding is bounded; fields are bounded in all", function()
        local data = "--" .. BOUNDARY .. (" "):rep(5000)
        test.eq(select(3, parse(data, 100)), "invalid")
        local many = {}
        for i = 1, 10 do many[i] = ('Content-Disposition: form-data; name="f%d"\r\n\r\n'):format(i) .. ("x"):rep(100) end
        test.eq(select(3, parse(body(many), 50, {fields_bytes = 500})), "too_long")
    end)

    test("a file's type cannot carry new lines", function()
        test.raises(function() multipart.build({f = {content = "x", type = "text/plain\r\n\r\ninjected"}}) end,
                    "control characters")
    end)

    test("cookie prefixes are compared without case", function()
        test.raises(function() cookies.format("__HOST-id", "x", {secure = true}) end, "__Host-")
        test.eq(cookies.parse_set("a=b; Path=/" .. ("p"):rep(2000)).path, nil)
    end)
end)
