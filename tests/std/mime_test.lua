-- @std.mime (docs/specs/std-mime.md): the mime-db table with mime-types'
-- choices (expected values from mime-types 3.0.2 and mime-db 1.54.0), and
-- RFC 9110 Content-Type headers.
local mime = require("@std.mime")
local test = require("@std.test")

test.describe("types and extensions", function()
    test("common extensions, as mime-types answers", function()
        local expected = {
            html = "text/html", css = "text/css", js = "text/javascript", mjs = "text/javascript",
            json = "application/json", svg = "image/svg+xml", wasm = "application/wasm", woff2 = "font/woff2",
            png = "image/png", jpg = "image/jpeg", jpeg = "image/jpeg", txt = "text/plain", md = "text/markdown",
            csv = "text/csv", zip = "application/zip", gz = "application/gzip", pdf = "application/pdf",
            avif = "image/avif", webp = "image/webp", yaml = "text/yaml", toml = "application/toml",
            ts = "video/mp2t",
        }
        for ext, t in pairs(expected) do test.eq(mime.type(ext), t, ext) end
    end)

    test("extensions several types claim (mime-score)", function()
        local expected = {
            mp4 = "video/mp4", rtf = "application/rtf", xml = "application/xml", woff = "font/woff",
            wav = "audio/wav", mp3 = "audio/mpeg", ico = "image/vnd.microsoft.icon", exe = "application/x-msdos-program",
            m4a = "audio/mp4",
        }
        for ext, t in pairs(expected) do test.eq(mime.type(ext), t, ext) end
    end)

    test("paths, case and unknowns", function()
        test.eq(mime.type("index.html"), "text/html")
        test.eq(mime.type("photo.JPG"), "image/jpeg")
        test.eq(mime.type("/srv/www/archive.tar.gz"), "application/gzip")
        test.eq(mime.type("dir.d/README"), nil)
        test.eq(mime.type("file.unknownext"), nil)
        test.eq(mime.type(""), nil)
        test.eq(mime.type(".html"), "text/html")
    end)

    test("extension, extensions, charset, content_type, compressible", function()
        test.eq(mime.extension("application/json"), "json")
        test.eq(mime.extension("text/html; charset=utf-8"), "html")
        test.eq(mime.extension("TEXT/HTML"), "html")
        test.eq(mime.extensions("image/jpeg"), {"jpg", "jpeg", "jpe"})
        test.eq(mime.extension("application/x-nothing"), nil)
        test.eq(mime.charset("application/json"), "UTF-8")
        test.eq(mime.charset("text/x-anything"), "UTF-8")
        test.eq(mime.charset("image/png"), nil)
        test.eq(mime.content_type("style.css"), "text/css; charset=utf-8")
        test.eq(mime.content_type("application/json"), "application/json; charset=utf-8")
        test.eq(mime.content_type("image.png"), "image/png")
        test.eq(mime.content_type("text/html; charset=latin1"), "text/html; charset=latin1")
        test.eq(mime.content_type("nothing.zzz"), nil)
        test.eq({mime.compressible("text/html"), mime.compressible("image/png"), mime.compressible("x/y")},
            {true, false, nil})
    end)
end)

test.describe("Content-Type headers (RFC 9110)", function()
    test("parse", function()
        local t = assert(mime.parse('Text/Plain; Charset="UTF-8"'))
        test.eq({t.type, t.subtype, t.params}, {"text", "plain", {charset = "UTF-8"}})
        t = assert(mime.parse('multipart/form-data; boundary=----x; name="a \\"b\\" \\\\c" ;'))
        test.eq(t.params, {boundary = "----x", name = 'a "b" \\c'})
        test.eq(assert(mime.parse("application/json")).params, {})
        for _, bad in ipairs({"", "text", "text/", "/plain", "te xt/plain", "text/plain; charset", "text/plain; =x",
            'text/plain; a="unterminated', "text/plain; a=b c", "text/plain; a=b; a=c"}) do
            local v, _, code = mime.parse(bad)
            test.eq({v, code}, {nil, "invalid"}, bad)
        end
    end)

    test("format", function()
        test.eq(mime.format({type = "text", subtype = "html", params = {charset = "utf-8"}}), "text/html; charset=utf-8")
        test.eq(mime.format({type = "multipart", subtype = "form-data", params = {boundary = "a b", z = "1", a = 'q"'}}),
            'multipart/form-data; a="q\\""; boundary="a b"; z=1')
        local value = 'application/x; a="1 2"; b=x'
        test.eq(mime.format(assert(mime.parse(value))), value)
        test.raises(function() mime.format({type = "te xt", subtype = "plain"}) end, "token")
    end)

    test("the alias", function()
        test.ok(require("std.mime") == mime)
        test.raises(function() mime.type(1) end, "string expected")
    end)
end)
