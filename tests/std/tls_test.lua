-- @std.tls (docs/specs/std-tls.md): handshakes, verification, reading and
-- writing over loopback, with the certificates of tests/std/tls_data/
-- (made by its make.sh with OpenSSL). Both ends are this module: a server
-- in a task and a client in the main code, or one of them in a program
-- without @std.async.
local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local net = require("@std.net")
local process = require("@std.process")
local test = require("@std.test")
local tls = require("@std.tls")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local DATA = "tests/std/tls_data/"
local CA = DATA .. "ca.pem"

local function server_opts(name, extra)
    local opts = {cert = DATA .. name .. ".pem", key = DATA .. name .. ".key"}
    for key, value in pairs(extra or {}) do opts[key] = value end
    return opts
end

-- A server in a task: accepts one client, gives it to `handler` and closes
-- both. -> port, the task (its result: handler's, or accept's error).
local function serve(opts, handler)
    local server = assert(tls.listen("127.0.0.1", 0, opts))
    local _, port = server:address()
    local task = async.spawn(function()
        local conn, message, code = server:accept({timeout = 20})
        local result
        if conn then
            result = {handler(conn)}
            conn:close()
        else
            result = {nil, message, code}
        end
        server:close()
        return unpack(result)
    end)
    return port, task
end

local function echo_line(conn, timeout)
    local line = assert(conn:read_line({timeout = timeout or 10}))
    assert(conn:write(line .. "\n"))
    return line
end

local function idle() return true end

local function client(port, opts)
    local o = {ca = CA, timeout = 10}
    for key, value in pairs(opts or {}) do o[key] = value end
    return tls.connect("localhost", port, o)
end

-- Programs run with luna (nothing from the host).
local DIR = assert(fs.temp_dir())
local count = 0
test.after_all(function() fs.remove(DIR, {recursive = true}) end)

local function program(source)
    count = count + 1
    local file = ("%s/p%d.lua"):format(DIR, count)
    assert(fs.write(file, source))
    return {LUNA, "run", file}
end

test.describe("handshake and data", function()
    test("TLS 1.3 by default: a line each way", function()
        local port, server = serve(server_opts("server"), function(conn)
            return echo_line(conn), conn:version()
        end)
        local conn = assert(client(port))
        assert(conn:write("hello\n"))
        test.eq(conn:read_line(), "hello")
        test.eq({conn:version(), conn:hostname()}, {"TLSv1.3", "localhost"})
        assert(conn:cipher():find("^TLS1%-3%-"), conn:cipher())
        conn:close()
        test.eq({server:wait()}, {"hello", "TLSv1.3"})
    end)

    test("TLS 1.2: ECDHE and an AEAD, with an ECDSA and an RSA certificate", function()
        for _, name in ipairs({"server", "server_rsa"}) do
            local port, server = serve(server_opts(name), echo_line)
            local conn = assert(client(port, {versions = {max = "1.2"}}))
            assert(conn:write("x\n"))
            test.eq(conn:read_line(), "x")
            test.eq(conn:version(), "TLSv1.2")
            local cipher = conn:cipher()
            assert(cipher:find("ECDHE", 1, true) and (cipher:find("GCM", 1, true) or cipher:find("CHACHA", 1, true)),
                   cipher)
            assert(cipher:find(name == "server" and "ECDSA" or "RSA", 1, true), cipher)
            conn:close()
            server:wait()
        end
    end)

    test("a server limited to TLS 1.3 refuses a client limited to 1.2", function()
        local port, server = serve(server_opts("server", {versions = {min = "1.3"}}), echo_line)
        local conn, _, code = client(port, {versions = {max = "1.2"}})
        test.eq({conn, code}, {nil, "tls"})
        local _, _, server_code = server:wait()
        test.eq(server_code, "tls")
    end)

    test("an address is verified against the certificate's iPAddress entries", function()
        local port, server = serve(server_opts("server"), echo_line)
        local conn = assert(tls.connect("127.0.0.1", port, {ca = CA, timeout = 10}))
        assert(conn:write("ip\n"))
        test.eq(conn:read_line(), "ip")
        conn:close()
        server:wait()
    end)

    test("the reading methods and their limits, over records of every size", function()
        local big = ("0123456789abcdef"):rep(65536)       -- 1 MiB: many records
        local port, server = serve(server_opts("server"), function(conn)
            assert(conn:write("line one\r\nline two\n"))
            assert(conn:write("abcdef"))
            assert(conn:write(big))
            assert(conn:write(("x"):rep(70000) .. "\n"))
            assert(conn:write("tail"))
            return true
        end)
        local conn = assert(client(port))
        test.eq({conn:read_line(), conn:read_line()}, {"line one", "line two"})
        test.eq(conn:read_exact(3), "abc")
        test.eq(conn:read(3), "def")
        test.eq(#conn:read_exact(#big), #big)
        local line, message, code = conn:read_line()
        test.eq({line, code}, {nil, "too_long"})
        assert(message:find("^tls%.read_line"), message)
        conn:close()
        server:wait()
    end)

    test("read_all reads up to close_notify", function()
        local port, server = serve(server_opts("server"), function(conn)
            assert(conn:write(("y"):rep(100000)))
            return true
        end)
        local conn = assert(client(port))
        test.eq(#assert(conn:read_all({timeout = 10})), 100000)
        test.eq(conn:read(), nil)
        conn:close()
        server:wait()
    end)

    test("a peer that drops the connection without close_notify is closed, after its data", function()
        local port, server = serve(server_opts("server"), function(conn)
            assert(conn:write("data\n"))
            conn.sock.established = false        -- closes without close_notify
            conn:close()
            return true
        end)
        local conn = assert(client(port))
        test.eq(conn:read_line(), "data")
        local data, message, code = conn:read()
        test.eq({data, code}, {nil, "closed"})
        assert(message:find("close_notify", 1, true), message)
        conn:close()
        server:wait()
    end)

    test("writes of several tasks are not mixed", function()
        local port, server = serve(server_opts("server"), function(conn)
            return assert(conn:read_all({timeout = 10}))
        end)
        local conn = assert(client(port))
        local a, b = ("a"):rep(200000), ("b"):rep(200000)
        async.group(function(g)
            g:spawn(function() assert(conn:write(a)) end)
            g:spawn(function() assert(conn:write(b)) end)
        end)
        -- The graceful end: a TLS 1.3 server's ticket arriving at a closed
        -- socket would reset the connection before the server read it all.
        assert(conn:shutdown("write"))
        test.eq(conn:read_all({timeout = 10}), "")
        conn:close()
        local got = server:wait()
        assert(got == a .. b or got == b .. a, "the writes were mixed")
    end)

    test("several connections at once, in tasks", function()
        local server = assert(tls.listen("127.0.0.1", 0, server_opts("server", {timeout = 120})))
        local _, port = server:address()
        local accepter = async.spawn(function()
            async.group(function(g)
                for _ = 1, 8 do
                    local conn = assert(server:accept({timeout = 120}))
                    g:spawn(function()
                        echo_line(conn, 120)
                        conn:close()
                    end)
                end
            end)
            server:close()
        end)
        local lines = async.group(function(g)
            for i = 1, 8 do
                g:spawn(function()
                    local conn = assert(client(port, {timeout = 120}))
                    assert(conn:write(i .. "\n"))
                    local line = conn:read_line({timeout = 120})
                    conn:close()
                    return line
                end)
            end
        end)
        accepter:wait()
        test.eq(lines, {"1", "2", "3", "4", "5", "6", "7", "8"})
    end)
end)

test.describe("ALPN and wrap", function()
    test("ALPN: the server's preference among what the client offers", function()
        local port, server = serve(server_opts("server", {alpn = {"h2", "http/1.1"}}), function(conn)
            return conn:alpn()
        end)
        local conn = assert(client(port, {alpn = {"http/1.1", "h2"}}))
        test.eq(conn:alpn(), "h2")
        conn:close()
        test.eq(server:wait(), "h2")
    end)

    test("ALPN: nothing in common is a failed handshake; no ALPN is nil", function()
        local port, server = serve(server_opts("server", {alpn = {"h2"}}), idle)
        local conn, _, code = client(port, {alpn = {"http/1.1"}})
        test.eq({conn, code}, {nil, "tls"})
        server:wait()
        port, server = serve(server_opts("server", {alpn = {"h2"}}), idle)
        conn = assert(client(port))
        test.eq(conn:alpn(), nil)
        conn:close()
        server:wait()
    end)

    -- A plaintext server that says hello, waits for STARTTLS and wraps.
    local function starttls_server(extra)
        local listener = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = listener:address()
        local config = assert(tls.server_config(server_opts("server")))
        local task = async.spawn(function()
            local raw = assert(listener:accept({timeout = 10}))
            listener:close()
            assert(raw:write("220 ready\n" .. (extra or "")))
            local line = raw:read_line({timeout = 10})
            if line ~= "STARTTLS" then raw:close() return line end
            assert(raw:write("220 go\n"))
            local secure, message, code = tls.wrap(raw, config)
            if not secure then return nil, message, code end
            local got = echo_line(secure)
            secure:close()
            return got
        end)
        return port, task
    end

    test("wrap after a plaintext exchange (STARTTLS), both sides", function()
        local port, server = starttls_server()
        local raw = assert(net.tcp.connect("127.0.0.1", port))
        test.eq(raw:read_line(), "220 ready")
        assert(raw:write("STARTTLS\n"))
        test.eq(raw:read_line(), "220 go")
        local conn = assert(tls.wrap(raw, {hostname = "localhost", ca = CA, timeout = 10}))
        test.eq({raw:read_line()}, {nil, "net.read_line: the socket is closed", "closed"})
        assert(conn:write("secret\n"))
        test.eq(conn:read_line(), "secret")
        conn:close()
        test.eq(server:wait(), "secret")
    end)

    test("wrap refuses bytes that arrived before the handshake", function()
        local port, server = starttls_server("injected\n")
        local raw = assert(net.tcp.connect("127.0.0.1", port))
        test.eq(raw:read_line(), "220 ready")
        local deadline = os.time() + 5
        while raw.size == 0 and os.time() < deadline do async.sleep(0.01) end   -- "injected" is buffered
        local conn, message, code = tls.wrap(raw, {hostname = "localhost", ca = CA})
        test.eq({conn, code}, {nil, "invalid"})
        assert(message:find("unread data", 1, true), message)
        raw:close()
        server:wait()
    end)
end)

test.describe("introspection", function()
    test("a server's hostname: the client's SNI, nil when it connected to an address", function()
        local port, server = serve(server_opts("server"), function(conn) return conn:hostname() or "none" end)
        assert(tls.connect("127.0.0.1", port, {ca = CA, timeout = 10})):close()
        test.eq(server:wait(), "none")
    end)

    test("shutdown of a connection closed while it waited for a write: closed, not an error", function()
        local port, server = serve(server_opts("server"), function()
            async.sleep(0.5)                          -- reads nothing for a while
            return true
        end)
        local conn = assert(client(port))
        local writer = async.spawn(function() return conn:write(("w"):rep(8388608)) end)
        async.sleep(0.05)
        local shutting = async.spawn(function() return conn:shutdown("write") end)
        async.sleep(0.05)
        conn:close()
        local r = {shutting:wait()}
        test.eq({r[1], r[3]}, {nil, "closed"})
        writer:wait()
        server:wait()
    end)

    test("a closed connection answers nil, and reading it is closed", function()
        local port, server = serve(server_opts("server"), idle)
        local conn = assert(client(port))
        conn:close()
        test.eq({conn:version(), conn:cipher(), conn:alpn(), conn:peer_certificate(), conn:session()},
                {nil, nil, nil, nil, nil})
        local data, _, code = conn:read()
        test.eq({data, code}, {nil, "closed"})
        conn:close()                                    -- again: nothing
        server:wait()
    end)
end)

test.describe("without @std.async", function()
    test("a client in a program without tasks", function()
        local port, server = serve(server_opts("server"), echo_line)
        local r = assert(process.run(program(([[
local tls = require("@std.tls")
local conn = assert(tls.connect("localhost", %d, {ca = %q, timeout = 10}))
assert(conn:write("plain\n"))
print(conn:read_line(), conn:version(), package.loaded["@std.async"] == nil)
conn:close()
]]):format(port, CA)), {timeout = 30}))
        test.eq({r.stdout, r.stderr, r.code}, {"plain\tTLSv1.3\ttrue\n", "", 0})
        test.eq(server:wait(), "plain")
    end)

    test("a server in a program without tasks", function()
        local child = assert(process.spawn(program(([[
io.stdout:setvbuf("no")
local tls = require("@std.tls")
local server = assert(tls.listen("127.0.0.1", 0, {cert = %q, key = %q}))
print(select(2, server:address()))
local conn = assert(server:accept({timeout = 20}))
local line = assert(conn:read_line({timeout = 10}))
assert(conn:write(line:upper() .. "\n"))
conn:close()
server:close()
]]):format(DATA .. "server.pem", DATA .. "server.key")), {stdout = "pipe"}))
        local port = tonumber(child:lines()())
        local conn = assert(client(port))
        assert(conn:write("shout\n"))
        test.eq(conn:read_line(), "SHOUT")
        conn:close()
        test.eq(assert(child:wait(10)).code, 0)
    end)
end)

test.describe("verification", function()
    test.each({
        {name = "an expired certificate", cert = "expired", reason = "expired"},
        {name = "a certificate not valid yet", cert = "future", reason = "not yet valid"},
        {name = "another name", cert = "wrong_name", reason = "name mismatch"},
        {name = "another CA", cert = "untrusted", reason = "untrusted"},
        {name = "a chain without its intermediate", cert = "chained", reason = "untrusted"},
        {name = "a name only in the subject's CN", cert = "cn_only", reason = "name mismatch"},
        {name = "a name only as a URI entry", cert = "uri_only", reason = "name mismatch"},
    }, function(case)
        local port, server = serve(server_opts(case.cert), echo_line)
        local conn, message, code = client(port)
        test.eq({conn, code}, {nil, "certificate"})
        assert(message:find(case.reason, 1, true), message)
        assert(message:find("^tls%.connect:"), message)
        server:wait()
    end)

    test("the system's roots (or the bundled ones) do not trust the test CA", function()
        local port, server = serve(server_opts("server"), echo_line)
        local conn, message, code = tls.connect("localhost", port, {timeout = 10})
        test.eq({conn, code}, {nil, "certificate"})
        assert(message:find("untrusted", 1, true), message)
        server:wait()
    end)

    test("a chain with its intermediate", function()
        local port, server = serve({cert = DATA .. "chained_full.pem", key = DATA .. "chained.key"}, echo_line)
        local conn = assert(client(port))
        assert(conn:write("chain\n"))
        test.eq(conn:read_line(), "chain")
        conn:close()
        server:wait()
    end)

    test("an address is not a name: 127.0.0.1 does not match a DNS entry", function()
        local port, server = serve(server_opts("a"), echo_line)      -- DNS:a.example only
        local conn, message, code = tls.connect("127.0.0.1", port, {ca = CA, timeout = 10})
        test.eq({conn, code}, {nil, "certificate"})
        assert(message:find("name mismatch", 1, true), message)
        server:wait()
    end)

    test("hostname verifies another name than the one connected to", function()
        local port, server = serve(server_opts("a"), idle)
        local conn = assert(tls.connect("127.0.0.1", port, {ca = CA, hostname = "a.example", timeout = 10}))
        test.eq(conn:hostname(), "a.example")
        conn:close()
        server:wait()
    end)

    test("the peer's certificate", function()
        local port, server = serve(server_opts("server"), idle)
        local conn = assert(client(port))
        local cert = assert(conn:peer_certificate())
        test.eq({cert.subject, cert.issuer, cert.sans}, {"CN=server", "CN=Luna Test CA",
                                                         {"localhost", "127.0.0.1", "::1"}})
        assert(cert.not_before:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$"), cert.not_before)
        assert(cert.sha256:match("^%x+$") and #cert.sha256 == 64, cert.sha256)
        test.eq(cert.pin, (assert(fs.read(DATA .. "server.pin")):gsub("%s+$", "")))
        conn:close()
        server:wait()
    end)
end)

test.describe("servers under attack", function()
    test("a client that connects and leaves is not the server closing", function()
        local server = assert(tls.listen("127.0.0.1", 0, server_opts("server")))
        local _, port = server:address()
        local loop = async.spawn(function()
            local served, failures = {}, {}
            while true do
                local conn, _, code = server:accept()
                if conn then
                    served[#served + 1] = echo_line(conn)
                    conn:close()
                elseif code == "closed" then
                    return served, failures
                else
                    failures[#failures + 1] = code
                end
            end
        end)
        assert(net.tcp.connect("127.0.0.1", port)):close()
        local conn = assert(client(port))
        assert(conn:write("still here\n"))
        test.eq(conn:read_line(), "still here")
        conn:close()
        server:close()
        local served, failures = loop:wait()
        test.eq({served, failures}, {{"still here"}, {"reset"}})
    end)

    test("silent clients do not hold accept: handshakes run at once", function()
        -- Each handshake may take 60 s: accept taking them one at a time
        -- would wait that long for the first silent client. Half of it is
        -- room for qemu on a loaded machine.
        local port, server = serve(server_opts("server", {timeout = 60}), echo_line)
        local silent = {}
        for i = 1, 4 do silent[i] = assert(net.tcp.connect("127.0.0.1", port)) end
        local started = async.now()
        local conn = assert(client(port, {timeout = 60}))
        assert(conn:write("first\n"))
        test.eq(conn:read_line({timeout = 60}), "first")
        assert(async.now() - started < 30, "accept waited for the silent clients")
        conn:close()
        test.eq(server:wait(), "first")
        for _, raw in ipairs(silent) do raw:close() end
    end)

    test("a timeout around accept does not stop the handshakes the next call takes", function()
        local server = assert(tls.listen("127.0.0.1", 0, server_opts("server")))
        local _, port = server:address()
        local raw = assert(net.tcp.connect("127.0.0.1", port))      -- its hello comes later
        local first = {async.timeout(0.2, server.accept, server)}
        test.eq(first[3], "timeout")
        local client_task = async.spawn(function()
            return tls.wrap(raw, {hostname = "localhost", ca = CA, timeout = 10})
        end)
        local conn = assert(server:accept({timeout = 10}))
        assert(client_task:wait()):close()
        conn:close()
        server:close()
    end)

    test("two tasks in accept at once: each gets a client", function()
        local server = assert(tls.listen("127.0.0.1", 0, server_opts("server")))
        local _, port = server:address()
        local callers = {}
        for i = 1, 2 do
            callers[i] = async.spawn(function()
                local conn = assert(server:accept({timeout = 10}))
                local line = echo_line(conn)
                conn:close()
                return line
            end)
        end
        async.sleep(0.05)
        local lines = async.group(function(g)
            for i = 1, 2 do
                g:spawn(function()
                    local conn = assert(client(port))
                    assert(conn:write("caller" .. i .. "\n"))
                    local line = conn:read_line()
                    conn:close()
                    return line
                end)
            end
        end)
        table.sort(lines)
        test.eq(lines, {"caller1", "caller2"})
        callers[1]:wait()
        callers[2]:wait()
        server:close()
    end)

    test("many clients at once: none is dropped", function()
        -- More clients than places (64), with time to spare: under qemu a
        -- hundred handshakes take seconds; what matters is that none is lost.
        local server = assert(tls.listen("127.0.0.1", 0, server_opts("server", {backlog = 256, timeout = 120})))
        local _, port = server:address()
        local N = 100
        local serving = async.spawn(function()
            for _ = 1, N do
                local conn = assert(server:accept({timeout = 120}))
                async.spawn(function()
                    echo_line(conn, 120)
                    conn:close()
                end)
            end
        end)
        local lines = async.group(function(g)
            for i = 1, N do
                g:spawn(function()
                    local conn = assert(client(port, {timeout = 120}))
                    assert(conn:write(i .. "\n"))
                    local line = conn:read_line({timeout = 120})
                    conn:close()
                    return line
                end)
            end
        end)
        serving:wait()
        server:close()
        local ok = 0
        for i = 1, N do if lines[i] == tostring(i) then ok = ok + 1 end end
        test.eq(ok, N)
    end)

    test("server-side wrap has the default handshake timeout", function()
        local config = assert(tls.server_config(server_opts("server", {timeout = 0.2})))
        local listener = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = listener:address()
        local raw = assert(net.tcp.connect("127.0.0.1", port))
        local accepted = assert(listener:accept({timeout = 10}))
        local conn, _, code = tls.wrap(accepted, config)
        test.eq({conn, code}, {nil, "timeout"})
        raw:close()
        listener:close()
    end)
end)

test.describe("server options", function()
    local SNI = {
        cert = DATA .. "server.pem", key = DATA .. "server.key",
        certs = {["a.example"] = {cert = DATA .. "a.pem", key = DATA .. "a.key"},
                 ["*.b.example"] = {cert = DATA .. "b.pem", key = DATA .. "b.key"}},
    }

    -- The certificate a server with `opts` gives for `name`, and the name it saw.
    local function served_for(opts, name)
        local port, server = serve(opts, function(conn) return conn:hostname() end)
        local conn, message, code = tls.connect("127.0.0.1", port, {ca = CA, hostname = name, timeout = 10})
        local subject = conn and conn:peer_certificate().subject
        if conn then conn:close() end
        local seen = server:wait()
        return subject, seen, conn == nil and code or nil, message
    end

    test("SNI: an exact name, a wildcard, any other name gets cert/key", function()
        test.eq({served_for(SNI, "a.example")}, {"CN=a", "a.example"})
        test.eq({served_for(SNI, "x.b.example")}, {"CN=b", "x.b.example"})
        test.eq({served_for(SNI, "A.EXAMPLE")}, {"CN=a", "A.EXAMPLE"})
        test.eq({served_for(SNI, "localhost")}, {"CN=server", "localhost"})
    end)

    test("SNI: a wildcard covers one label only", function()
        local subject, _, code, message = served_for(SNI, "y.x.b.example")
        test.eq({subject, code}, {nil, "certificate"})      -- the default certificate: another name
        assert(message:find("name mismatch", 1, true), message)
    end)

    test("SNI: without cert/key, a name of no entry is refused", function()
        local only = {certs = SNI.certs}
        local _, _, code = served_for(only, "localhost")
        test.eq(code, "tls")
        test.eq({served_for(only, "a.example")}, {"CN=a", "a.example"})
    end)

    test("certs: a name that is not a host or a wildcard raises", function()
        test.raises(function()
            tls.listen("127.0.0.1", 0, {certs = {["a.*.example"] = {cert = CA, key = CA}}})
        end, "not a host name")
        test.raises(function() tls.listen("127.0.0.1", 0, {certs = {["a example"] = {}}}) end, "not a host name")
    end)

    test("a password-protected key: with the password, without it, a wrong one", function()
        local opts = {cert = DATA .. "server.pem", key = DATA .. "server_encrypted.key", password = "luna-test"}
        local port, server = serve(opts, echo_line)
        local conn = assert(client(port))
        assert(conn:write("locked\n"))
        test.eq(conn:read_line(), "locked")
        conn:close()
        server:wait()
        opts.password = nil
        local s, message, code = tls.listen("127.0.0.1", 0, opts)
        test.eq({s, code}, {nil, "invalid"})
        assert(message:find("needs a password", 1, true), message)
        opts.password = "wrong"
        s, message, code = tls.listen("127.0.0.1", 0, opts)
        test.eq({s, code}, {nil, "invalid"})
        assert(message:find("wrong password", 1, true), message)
    end)

    test("certificates and keys as PEM text", function()
        local port, server = serve({cert = assert(fs.read(DATA .. "server.pem")),
                                    key = assert(fs.read(DATA .. "server.key"))}, echo_line)
        local conn = assert(client(port, {ca = assert(fs.read(CA))}))
        assert(conn:write("text\n"))
        test.eq(conn:read_line(), "text")
        conn:close()
        server:wait()
    end)

    test("tickets: on by default (TLS 1.3 gives a session), off gives none", function()
        for _, tickets in ipairs({true, false}) do
            local port, server = serve(server_opts("server", {tickets = tickets}), echo_line)
            local conn = assert(client(port))
            assert(conn:write("t\n"))
            assert(conn:read_line())
            test.eq(conn:session() ~= nil, tickets)
            conn:close()
            server:wait()
        end
    end)
end)

test.describe("client options", function()
    test("pins: one of the list must match the server's key", function()
        local right = (assert(fs.read(DATA .. "server.pin")):gsub("%s+$", ""))
        local wrong = (assert(fs.read(DATA .. "untrusted.pin")):gsub("%s+$", ""))
        local port, server = serve(server_opts("server"), idle)
        local conn, message, code = client(port, {pin = wrong})
        test.eq({conn, code}, {nil, "certificate"})
        assert(message:find("no pin", 1, true), message)
        server:wait()
        port, server = serve(server_opts("server"), idle)
        conn = assert(client(port, {pin = {wrong, right}}))
        conn:close()
        server:wait()
    end)

    test("insecure with a pin: the pin alone decides", function()
        local pin = (assert(fs.read(DATA .. "untrusted.pin")):gsub("%s+$", ""))
        local port, server = serve(server_opts("untrusted"), idle)
        local conn = assert(tls.connect("localhost", port, {insecure = true, pin = pin, timeout = 10}))
        conn:close()
        server:wait()
        local other = (assert(fs.read(DATA .. "server.pin")):gsub("%s+$", ""))
        port, server = serve(server_opts("untrusted"), idle)
        local _, _, code = tls.connect("localhost", port, {insecure = true, pin = other, timeout = 10})
        test.eq(code, "certificate")
        server:wait()
    end)

    test("ca: a list of roots", function()
        local port, server = serve(server_opts("server"), idle)
        local conn = assert(client(port, {ca = {DATA .. "other_ca.pem", CA}}))
        conn:close()
        server:wait()
    end)

    -- Runs a client program (`port` is the server's) against a server of
    -- this process that serves `count` connections, with `env`: the result.
    local function client_program(server_name, count, source, env)
        local server = assert(tls.listen("127.0.0.1", 0, server_opts(server_name)))
        local _, port = server:address()
        local serving = async.spawn(function()
            for _ = 1, count do
                local conn = server:accept({timeout = 20})
                if conn then conn:close() end
            end
            server:close()
        end)
        local r = assert(process.run(program(("local tls = require('@std.tls')\nlocal port = %d\n"):format(port)
            .. source), {env = env, timeout = 30}))
        serving:wait()
        return r
    end

    test("insecure warns once on stderr", function()
        local r = client_program("untrusted", 2, [[
for _ = 1, 2 do
    assert(tls.connect("localhost", port, {insecure = true, timeout = 10})):close()
end
print("ok")
]])
        test.eq(r.stdout, "ok\n")
        local _, warnings = r.stderr:gsub("insecure = true", "")
        test.eq(warnings, 1)
    end)

    test("SSL_CERT_FILE is the system's store", function()
        local r = client_program("server", 1, [[
local conn, _, code = tls.connect("localhost", port, {timeout = 10})
print(conn ~= nil, code)
if conn then conn:close() end
]], {SSL_CERT_FILE = CA})
        test.eq(r.stdout, "true\tnil\n")
    end)

    test("SSLKEYLOGFILE: NSS key log lines, only when set, readable by the owner only", function()
        local log = DIR .. "/keys.log"
        local source = ([[
for _, v in ipairs({"1.2", "1.3"}) do
    assert(tls.connect("localhost", port, {ca = %q, timeout = 10, versions = {min = v, max = v}})):close()
end
]]):format(CA)
        test.eq(client_program("server", 2, source, {SSLKEYLOGFILE = log}).code, 0)
        local text = "\n" .. assert(fs.read(log))
        for _, label in ipairs({"CLIENT_RANDOM", "CLIENT_HANDSHAKE_TRAFFIC_SECRET", "SERVER_HANDSHAKE_TRAFFIC_SECRET",
                                "CLIENT_TRAFFIC_SECRET_0", "SERVER_TRAFFIC_SECRET_0"}) do
            assert(text:find("\n" .. label .. " " .. ("%x"):rep(64) .. " %x+\n"), label)
        end
        test.eq(tostring(assert(fs.stat(log)).mode), "600")
        assert(fs.remove(log))
        test.eq(client_program("server", 2, source, {SSLKEYLOGFILE = false}).code, 0)
        test.eq(fs.exists(log), false)
    end)
end)

test.describe("client certificates (mTLS)", function()
    test("required: a client certificate from the CA passes, the server sees it", function()
        local port, server = serve(server_opts("server", {client_auth = {ca = CA}}), function(conn)
            local cert = conn:peer_certificate()
            echo_line(conn)
            return cert and cert.subject
        end)
        local conn = assert(client(port, {cert = DATA .. "client.pem", key = DATA .. "client.key"}))
        assert(conn:write("me\n"))
        test.eq(conn:read_line(), "me")
        conn:close()
        test.eq(server:wait(), "CN=client")
    end)

    test("required: no certificate or another CA's is refused on the server", function()
        for _, opts in ipairs({{}, {cert = DATA .. "other_client.pem", key = DATA .. "other_client.key"}}) do
            local port, server = serve(server_opts("server", {client_auth = {ca = CA}}), echo_line)
            local conn = client(port, opts)
            if conn then
                conn:write("x\n")
                conn:read_line()
                conn:close()
            end
            local _, _, code = server:wait()
            test.eq(code, "certificate")
        end
    end)

    test("tickets are off by default with client_auth (a TLS 1.3 ticket skips the certificate)", function()
        local port, server = serve(server_opts("server", {client_auth = {ca = CA}}), echo_line)
        local conn = assert(client(port, {cert = DATA .. "client.pem", key = DATA .. "client.key"}))
        assert(conn:write("x\n"))
        assert(conn:read_line())
        test.eq(conn:session(), nil)
        conn:close()
        server:wait()
    end)

    test("optional: an unverified certificate is never shown to the server", function()
        local port, server = serve(server_opts("server", {client_auth = {ca = CA, required = false}}), function(conn)
            local cert = conn:peer_certificate()
            echo_line(conn)
            return cert == nil
        end)
        local conn = assert(client(port, {cert = DATA .. "other_client.pem", key = DATA .. "other_client.key"}))
        assert(conn:write("x\n"))
        test.eq(conn:read_line(), "x")
        conn:close()
        test.eq(server:wait(), true)
    end)
end)

test.describe("sessions", function()
    -- Connects, reads a line (TLS 1.3's ticket comes first) and returns the
    -- connection's session and peer certificate.
    local function session_from(port, opts)
        local conn = assert(client(port, opts))
        assert(conn:write("s\n"))
        assert(conn:read_line())
        local session, cert = conn:session(), conn:peer_certificate()
        conn:close()
        return session, cert
    end

    test("resumption, with TLS 1.2 and 1.3, also with pins", function()
        for _, version in ipairs({"1.2", "1.3"}) do
            local pin = (assert(fs.read(DATA .. "server.pin")):gsub("%s+$", ""))
            local opts = {versions = {max = version}, pin = pin}
            local port, server = serve(server_opts("server"), echo_line)
            local session = assert(session_from(port, opts))
            server:wait()
            port, server = serve(server_opts("server"), echo_line)
            opts.session = session
            local _, cert = session_from(port, opts)
            server:wait()
            if version == "1.2" then assert(cert, "TLS 1.2 keeps the certificate") end
        end
    end)

    test("an insecure connection gives no session", function()
        local port, server = serve(server_opts("untrusted"), echo_line)
        local conn = assert(tls.connect("localhost", port, {insecure = true, timeout = 10}))
        assert(conn:write("x\n"))
        assert(conn:read_line())
        test.eq(conn:session(), nil)
        local cert = assert(conn:peer_certificate())
        test.eq(cert.verified, false)
        conn:close()
        server:wait()
    end)

    test("a session made under other roots is not resumed: the certificate is verified", function()
        -- A session from a client that trusted the other CA, offered to a
        -- client that trusts only the test CA, by the same untrusted server.
        local port, server = serve(server_opts("untrusted"), echo_line)
        local session = assert(session_from(port, {ca = DATA .. "other_ca.pem", versions = {max = "1.2"}}))
        server:wait()
        port, server = serve(server_opts("untrusted"), echo_line)
        local conn, message, code = client(port, {session = session, versions = {max = "1.2"}})
        test.eq({conn, code}, {nil, "certificate"})
        assert(message:find("untrusted", 1, true), message)
        server:wait()
    end)
end)

test.describe("failures", function()
    test("a timeout during the handshake (a server that never answers)", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        local silent = async.spawn(function() return server:accept({timeout = 10}) end)
        local conn, message, code = client(port, {timeout = 0.2})
        test.eq({conn, code}, {nil, "timeout"})
        assert(message:find("^tls%.connect"), message)
        local raw = silent:wait()
        if raw then raw:close() end
        server:close()
    end)

    test("a server's accept gives up on a client that never sends its hello", function()
        local port, server = serve(server_opts("server", {timeout = 0.2}), echo_line)
        local raw = assert(net.tcp.connect("127.0.0.1", port))
        local _, _, code = server:wait()
        test.eq(code, "timeout")
        raw:close()
    end)

    test("a peer that is not TLS", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        local plain = async.spawn(function()
            local raw = assert(server:accept({timeout = 10}))
            raw:write("HTTP/1.1 400 Bad Request\r\n\r\n")
            raw:close()
        end)
        local conn, _, code = client(port)
        assert(conn == nil and (code == "tls" or code == "closed" or code == "reset"), code)
        plain:wait()
        server:close()
    end)

    test("refused: the network's code passes through", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        server:close()
        local conn, message, code = client(port)
        test.eq({conn, code}, {nil, "refused"})
        assert(message:find("^tls%.connect"), message)
    end)

    test("bad options raise", function()
        test.raises(function() tls.connect("localhost", 1, {colour = 1}) end, "unknown option 'colour'")
        test.raises(function() tls.connect("localhost", 1, {versions = {min = "1.1"}}) end, '"1.2" or "1.3"')
        test.raises(function() tls.connect("localhost", 1, {versions = {min = "1.3", max = "1.2"}}) end, "above")
        test.raises(function() tls.connect("localhost", 1, {alpn = {}}) end, "alpn")
        test.raises(function() tls.connect("localhost", 1, {pin = "md5/abc"}) end, "pin")
        test.raises(function() tls.listen("127.0.0.1", 0, {}) end, "a certificate expected")
        local raw_server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = raw_server:address()
        local raw = assert(net.tcp.connect("127.0.0.1", port))
        test.raises(function() tls.wrap(raw, {ca = CA}) end, "hostname")
        raw:close()
        raw_server:close()
    end)

    test("a missing certificate file and a key of another certificate", function()
        local server, message, code = tls.listen("127.0.0.1", 0, {cert = DATA .. "nope.pem", key = DATA .. "server.key"})
        test.eq({server, code}, {nil, "not_found"})
        assert(message:find("^tls%.listen: cert"), message)
        server, message, code = tls.listen("127.0.0.1", 0, {cert = DATA .. "server.pem", key = DATA .. "a.key"})
        test.eq({server, code}, {nil, "invalid"})
        assert(message:find("does not match", 1, true), message)
    end)
end)
