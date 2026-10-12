-- binaries.sh: skip (internal parts of @std.http; their binaries test them through the API)
-- @std.http's HTTP/1.x on the wire (docs/specs/std-http.md): heads, bodies,
-- pipelining, limits, and a corpus of request smuggling and malformed
-- messages, each refused.
local async = require("@std.async")
local h1 = require("@std.http.internal.h1")
local http = require("@std.http")
local net = require("@std.net")
local test = require("@std.test")

local LIMITS = {head_bytes = 65536, url_bytes = 8192, fields = 100}

-- A connection that gives `data` in pieces of `size`, then the end.
local function pieces(data, size)
    local i = 1
    return {read = function()
        if i > #data then return nil end
        local piece = data:sub(i, i + (size or #data) - 1)
        i = i + #piece
        return piece
    end}
end

local function reader(data, size, kind, limits)
    return h1.reader(pieces(data, size), kind or "request", limits or LIMITS)
end

-- The whole body of the current message.
local function body(r)
    local out = {}
    while true do
        local piece, message, code = r:body()
        if not piece then
            if message then return nil, message, code end
            return table.concat(out)
        end
        out[#out + 1] = piece
    end
end

test.describe("requests", function()
    test("a GET: method, target, version, headers, keep-alive", function()
        for _, size in ipairs({1, 3, 1000}) do
            local r = reader("GET /a?b=1 HTTP/1.1\r\nHost: example.com\r\nAccept: */*\r\nX-Two: 1\r\nx-two: 2\r\n\r\n", size)
            local head = assert(r:head())
            test.eq({head.method, head.target, head.version, head.keep_alive, head.complete, head.chunked},
                    {"GET", "/a?b=1", "1.1", true, true, false}, "pieces of " .. size)
            test.eq({head.headers.host, head.headers["x-two"]}, {"example.com", "1, 2"})
            test.eq(body(r), "")
            test.eq(r:head(), nil, "the connection ended cleanly")
        end
    end)

    test("a body by Content-Length and by chunks, with trailers", function()
        local r = reader("POST /p HTTP/1.1\r\nHost: x\r\nContent-Length: 11\r\n\r\nhello world", 4)
        local head = assert(r:head())
        test.eq({head.content_length, head.complete}, {11, false})
        test.eq(body(r), "hello world")
        r = reader("POST /p HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n6;ext=1\r\n world\r\n"
                   .. "0\r\nX-Checksum: abc\r\n\r\n", 2)
        head = assert(r:head())
        test.eq(head.chunked, true)
        test.eq(body(r), "hello world")
        test.eq(r.trailers["x-checksum"], "abc")
    end)

    test("pipelined requests come one after another", function()
        local r = reader("GET /1 HTTP/1.1\r\nHost: x\r\n\r\nPOST /2 HTTP/1.1\r\nHost: x\r\nContent-Length: 3\r\n\r\nabc"
                         .. "GET /3 HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
        test.eq(assert(r:head()).target, "/1")
        test.eq(body(r), "")
        test.eq(assert(r:head()).target, "/2")
        test.eq(body(r), "abc")
        local third = assert(r:head())
        test.eq({third.target, third.keep_alive}, {"/3", false})
    end)

    test("HTTP/1.0 closes unless asked to keep alive", function()
        test.eq(assert(reader("GET / HTTP/1.0\r\n\r\n"):head()).keep_alive, false)
        test.eq(assert(reader("GET / HTTP/1.0\r\nConnection: keep-alive\r\n\r\n"):head()).keep_alive, true)
    end)

    test("an upgrade: what follows the head is the new protocol", function()
        local r = reader("GET /chat HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n\129\5hello")
        local head = assert(r:head())
        test.eq(head.upgrade, true)
        test.eq(r:rest(), "\129\5hello")
    end)

    test("a connection that ends inside a head or a body is closed", function()
        test.eq(select(3, reader("GET / HTTP/1.1\r\nHost:"):head()), "closed")
        local r = reader("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 10\r\n\r\nshort")
        assert(r:head())
        test.eq(select(3, body(r)), "closed")
    end)
end)

test.describe("limits", function()
    test("the request target", function()
        local r = reader("GET /" .. ("a"):rep(100) .. " HTTP/1.1\r\n\r\n", 7, "request",
                         {head_bytes = 1000, url_bytes = 50, fields = 10})
        local _, message, code, kind = r:head()
        test.eq({code, kind}, {"too_long", "url"})
        assert(message:find("target"), message)
    end)

    test("the head's bytes and its fields", function()
        local big = "GET / HTTP/1.1\r\nX: " .. ("v"):rep(2000) .. "\r\n\r\n"
        test.eq({select(3, reader(big, 100, "request", {head_bytes = 1000, fields = 10}):head())},
                {"too_long", "headers"})
        local many = {"GET / HTTP/1.1\r\n"}
        for i = 1, 11 do many[#many + 1] = ("X-%d: 1\r\n"):format(i) end
        many[#many + 1] = "\r\n"
        test.eq({select(3, reader(table.concat(many), nil, "request", {head_bytes = 1000, fields = 10}):head())},
                {"too_long", "headers"})
    end)

    test("trailers count toward the head's limits", function()
        local r = reader("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n1\r\na\r\n0\r\nT: "
                         .. ("t"):rep(500) .. "\r\n\r\n", 50, "request", {head_bytes = 200, fields = 10})
        assert(r:head())
        test.eq(select(3, body(r)), "too_long")
    end)
end)

-- Request smuggling and malformed messages (RFC 9112 §6.3, §11.2; the
-- published research of PortSwigger and others): every one is refused.
local CORPUS = {
    {"Content-Length and Transfer-Encoding", "POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"},
    {"two different Content-Lengths", "POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 4\r\nContent-Length: 5\r\n\r\nabcde"},
    {"a Content-Length list", "POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 4, 5\r\n\r\nabcde"},
    {"a signed Content-Length", "POST / HTTP/1.1\r\nHost: x\r\nContent-Length: +4\r\n\r\nabcd"},
    {"a Transfer-Encoding not ending in chunked", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked, identity\r\n\r\n0\r\n\r\n"},
    {"an unknown Transfer-Encoding", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: xchunked\r\n\r\n"},
    {"an empty Transfer-Encoding", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding:\r\n\r\n"},
    {"a space before the colon", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding : chunked\r\n\r\n0\r\n\r\n"},
    {"obsolete line folding", "GET / HTTP/1.1\r\nHost: x\r\nX: a\r\n b\r\n\r\n"},
    {"a bare LF line ending", "GET / HTTP/1.1\nHost: x\n\n"},
    {"a bare CR", "GET / HTTP/1.1\rHost: x\r\n\r\n"},
    {"a NUL in a value", "GET / HTTP/1.1\r\nHost: x\r\nX: a\0b\r\n\r\n"},
    {"a control character in a name", "GET / HTTP/1.1\r\nHost: x\r\nX\1Y: a\r\n\r\n"},
    {"a malformed chunk size", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\nz\r\n\r\n"},
    {"a chunk size that overflows", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\nffffffffffffffffff\r\n"},
    {"a chunk without its CRLF", "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabcX\r\n0\r\n\r\n"},
    {"an unknown version", "GET / HTTP/2.7\r\nHost: x\r\n\r\n"},
    {"a space in the target", "GET /a b HTTP/1.1\r\nHost: x\r\n\r\n"},
    {"a lowercase method", "get / HTTP/1.1\r\nHost: x\r\n\r\n"},
}

test.describe("smuggling and malformed messages", function()
    for _, case in ipairs(CORPUS) do
        test(case[1], function()
            for _, size in ipairs({1, #case[2]}) do
                local r = reader(case[2], size)
                local head, message, code = r:head()
                if head then head, message, code = body(r) end
                test.eq({head, code}, {nil, "invalid"}, ("%s, pieces of %d: %s"):format(case[1], size, tostring(message)))
            end
        end)
    end
end)

test.describe("responses", function()
    test("status, reason, a body by length, read until close, chunked", function()
        local r = reader("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nhi", 1, "response")
        local head = assert(r:head())
        test.eq({head.status, head.reason}, {200, "OK"})
        test.eq(body(r), "hi")
        r = reader("HTTP/1.1 200 OK\r\nConnection: close\r\n\r\nuntil the end", 3, "response")
        assert(r:head())
        test.eq({body(r), r.keep_alive}, {"until the end", false})
        r = reader("HTTP/1.1 201 Created\r\nTransfer-Encoding: chunked\r\n\r\n2\r\nok\r\n0\r\n\r\n", 5, "response")
        test.eq(assert(r:head()).status, 201)
        test.eq(body(r), "ok")
    end)

    test("a response to HEAD has no body whatever its head says", function()
        local r = reader("HTTP/1.1 200 OK\r\nContent-Length: 1000\r\n\r\nHTTP/1.1 204 No Content\r\n\r\n", nil, "response")
        r:skip_body()
        local head = assert(r:head())
        test.eq({head.content_length, head.complete}, {1000, true})
        test.eq(body(r), "")
        test.eq(assert(r:head()).status, 204)
    end)

    test("1xx before the final response; 204 and 304 without bodies", function()
        local r = reader("HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 103 Early Hints\r\nLink: </a.css>\r\n\r\n"
                         .. "HTTP/1.1 304 Not Modified\r\nETag: \"x\"\r\n\r\n", 4, "response")
        test.eq(assert(r:head()).status, 100)
        test.eq(body(r), "")
        test.eq(assert(r:head()).headers.link, "</a.css>")
        test.eq(body(r), "")
        test.eq(assert(r:head()).status, 304)
        test.eq(body(r), "")
    end)
end)

test.describe("writing", function()
    test("heads and chunks read back by the parser", function()
        local h = http.headers({["Content-Type"] = "text/plain"})
        h:add("Transfer-Encoding", "chunked")
        local trailers = http.headers({["X-Sum"] = "1"})
        local wire = h1.response_head(200, "OK", h) .. h1.chunk("hello ") .. h1.chunk("world") .. h1.last_chunk(trailers)
        test.eq(wire:sub(1, 17), "HTTP/1.1 200 OK\r\n")
        local r = reader(wire, 3, "response")
        test.eq(assert(r:head()).headers["content-type"], "text/plain")
        test.eq(body(r), "hello world")
        test.eq(r.trailers["x-sum"], "1")
        local request = h1.request_head("GET", "/x", http.headers({Host = "a"}))
        test.eq(request, "GET /x HTTP/1.1\r\nHost: a\r\n\r\n")
    end)
end)

test.describe("over a socket", function()
    test("a reader on a @std.net connection, with a timeout for a slow client", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        local client = assert(net.tcp.connect("127.0.0.1", port))
        local conn = assert(server:accept())
        async.spawn(function()
            client:write("GET /slow HTTP/1.1\r\nHo")
        end)
        local r = h1.reader(conn, "request", LIMITS)
        local _, _, code = r:head(0.2)
        test.eq(code, "timeout")
        client:close() conn:close() server:close()
    end)
end)

test.describe("found by review", function()
    test("a 1xx response with a body: the body is not read, and nothing escapes the limits", function()
        local r = reader("HTTP/1.1 150 X\r\nContent-Length: 100000000000\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok",
                         3, "response")
        test.eq(assert(r:head()).status, 150)
        test.eq(body(r), "")
        test.eq(assert(r:head()).status, 200)
        test.eq(body(r), "ok")
    end)

    test("after an upgrade the parser refuses more input", function()
        local r = reader("HTTP/1.1 101 Switching Protocols\r\nUpgrade: x\r\nConnection: Upgrade\r\n\r\nraw bytes", nil,
                         "response")
        local head = assert(r:head())
        test.eq({head.status, r.upgraded, r.keep_alive}, {101, true, false})
        test.eq(r:rest(), "raw bytes")
        local parser = require("@std.http.native.h1").parser("response", LIMITS)
        assert(parser:feed("HTTP/1.1 101 Switching Protocols\r\nUpgrade: x\r\nConnection: Upgrade\r\n\r\n", 1))
        local next, message, code = parser:feed("HTTP/1.1 200 OK\r\n\r\n", 1)
        test.eq({next, code}, {nil, "invalid"})
        assert(message:find("upgraded"), message)
    end)
end)

test.describe("found while building the server", function()
    test("three chunks and the end in one read: every chunk comes out", function()
        local r = reader("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n7\r\npart 1\n\r\n7\r\npart 2\n\r\n"
                         .. "7\r\npart 3\n\r\n0\r\n\r\n", nil, "response")
        assert(r:head())
        test.eq(body(r), "part 1\npart 2\npart 3\n")
    end)
end)
