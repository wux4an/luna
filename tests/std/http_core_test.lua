-- @std.http's shared values (docs/specs/std-http.md): status codes, errors,
-- headers, cookies, dates, negotiation, forms and multipart.
local http = require("@std.http")
local test = require("@std.test")

test.describe("status", function()
    test("every registered code by its name, one name per code", function()
        test.eq({http.status.ok, http.status.not_found, http.status.unprocessable_content,
                 http.status.content_too_large, http.status.non_authoritative_information,
                 http.status.http_version_not_supported, http.status.im_used, http.status.uri_too_long},
                {200, 404, 422, 413, 203, 505, 226, 414})
        test.eq({http.status.teapot, http.status.unprocessable_entity, http.status.unused}, {})
    end)

    test("text: the reason phrase; nil for an unregistered code", function()
        test.eq({http.status.text(404), http.status.text(200), http.status.text(510), http.status.text(299)},
                {"Not Found", "OK", "Not Extended", nil})
    end)

    test("classes", function()
        local s = http.status
        test.eq({s.is_informational(103), s.is_success(204), s.is_redirect(302), s.is_client_error(404),
                 s.is_server_error(503)}, {true, true, true, true, true})
        test.eq({s.is_success(302), s.is_redirect(200), s.is_client_error(500), s.is_server_error(499),
                 s.is_informational(200)}, {false, false, false, false, false})
        test.raises(function() s.is_success("200") end, "status code expected")
    end)
end)

test.describe("error", function()
    test("one function per 4xx and 5xx code, the reason phrase as default message", function()
        local err = http.error.not_found("no such user")
        test.eq({err.status, err.message, http.error.is(err)}, {404, "no such user", true})
        test.eq(http.error.unauthorized().message, "Unauthorized")
        test.eq(http.error.internal_server_error().status, 500)
        test.eq({http.error.ok, http.error.moved_permanently, http.error.is({status = 404})}, {nil, nil, false})
    end)

    test("details, headers, cause; tostring", function()
        local err = http.error.unprocessable_content("invalid input", {field = "email"})
        test.eq(err.details, {field = "email"})
        test.eq(tostring(http.error.not_found("no such user")), "404 Not Found: no such user")
        test.eq(tostring(http.error.forbidden()), "403 Forbidden")
        local cause = {}
        test.eq(http.error.bad_gateway(nil, nil, {cause = cause}).cause, cause)
        test.eq(http.error.bad_request(nil, nil, {headers = {["X-Reason"] = "x"}}).headers, {["X-Reason"] = "x"})
    end)

    test("Retry-After and Allow from their options", function()
        test.eq(http.error.too_many_requests(nil, nil, {retry_after = 30}).headers, {["Retry-After"] = "30"})
        test.eq(http.error.service_unavailable(nil, nil, {retry_after = 5}).headers["Retry-After"], "5")
        test.eq(http.error.method_not_allowed(nil, nil, {allow = {"GET", "HEAD"}}).headers, {Allow = "GET, HEAD"})
        test.raises(function() http.error.not_found(nil, nil, {retry_after = 1}) end, "retry_after")
        test.raises(function() http.error.too_many_requests(nil, nil, {retry_after = -1}) end, "retry_after")
    end)

    test("new: any 4xx or 5xx code", function()
        local err = http.error.new(418, "short and stout")
        test.eq({err.status, err.message, tostring(err)}, {418, "short and stout", "418: short and stout"})
        test.eq(http.error.new(499).message, "Error 499")
        test.raises(function() http.error.new(200) end, "4xx or 5xx")
        test.raises(function() http.error.new(600) end, "4xx or 5xx")
        test.raises(function() http.error.new(404.5) end, "4xx or 5xx")
    end)

    test("bad arguments raise", function()
        test.raises(function() http.error.not_found(42) end, "message")
        test.raises(function() http.error.not_found(nil, nil, {colour = 1}) end, "unknown option 'colour'")
        test.raises(function() http.error.not_found(nil, nil, {headers = {["Bad\nName"] = "x"}}) end, "header")
        test.raises(function() http.error.not_found(nil, nil, {headers = {X = "a\r\nb"}}) end, "header")
    end)
end)

test.describe("headers", function()
    test("case-insensitive, in the order given, repeated values joined", function()
        local h = http.headers({["Content-Type"] = "text/plain"})
        h:add("Vary", "Accept")
        h:add("vary", "Accept-Encoding")
        test.eq({h["content-type"], h["CONTENT-TYPE"], h:get("Content-Type"), h.vary}, 
                {"text/plain", "text/plain", "text/plain", "Accept, Accept-Encoding"})
        test.eq(h:all("Vary"), {"Accept", "Accept-Encoding"})
        test.eq(h:all("missing"), {})
        test.eq(h["missing"], nil)
        local seen = {}
        for name, value in h:pairs() do seen[#seen + 1] = name .. "=" .. value end
        test.eq(seen, {"Content-Type=text/plain", "Vary=Accept", "vary=Accept-Encoding"})
    end)

    test("set replaces every value, remove drops them", function()
        local h = http.headers()
        h:add("X-A", "1")
        h:add("x-a", "2")
        h:set("X-a", "3")
        test.eq(h:all("x-a"), {"3"})
        h:remove("X-A")
        test.eq({h["x-a"], #h:all("x-a")}, {nil, 0})
    end)

    test("Set-Cookie is never joined: indexing gives the first", function()
        local h = http.headers()
        h:add("Set-Cookie", "a=1")
        h:add("Set-Cookie", "b=2")
        test.eq({h["set-cookie"], h:all("set-cookie")}, {"a=1", {"a=1", "b=2"}})
    end)

    test("lists and numbers in a table; CR, LF, NUL and bad names raise", function()
        local h = http.headers({Accept = {"text/html", "application/json"}, ["Content-Length"] = 12})
        test.eq({h.accept, h["content-length"]}, {"text/html, application/json", "12"})
        test.raises(function() h:set("X", "a\r\nInjected: 1") end, "CR, LF or NUL")
        test.raises(function() h:add("Bad Name", "x") end, "not a token")
        test.raises(function() http.headers({X = {}}) end, "string expected")
        test.raises(function() http.headers("x") end, "a table expected")
    end)
end)
