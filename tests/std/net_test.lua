-- @std.net (docs/specs/std-net.md): addresses and networks, DNS, TCP, Unix
-- and UDP sockets, interfaces. Only loopback: no test needs the internet
-- or a DNS server.
local net = require("@std.net")
local test = require("@std.test")

test.describe("addresses", function()
    test.each({
        {name = "IPv4", text = "192.168.1.10", version = 4, canonical = "192.168.1.10"},
        {name = "IPv6, compressed", text = "2001:DB8:0:0:0:0:0:1", version = 6, canonical = "2001:db8::1"},
        {name = "IPv6, longest zero run", text = "2001:0:0:1:0:0:0:1", version = 6, canonical = "2001:0:0:1::1"},
        {name = "IPv6, first of equal runs", text = "2001:db8:0:0:1:0:0:1", version = 6, canonical = "2001:db8::1:0:0:1"},
        {name = "IPv6, a single zero is not compressed", text = "2001:db8:0:1:1:1:1:1", version = 6,
         canonical = "2001:db8:0:1:1:1:1:1"},
        {name = "IPv6, unspecified", text = "::", version = 6, canonical = "::"},
        {name = "IPv4-mapped", text = "::FFFF:10.0.0.1", version = 6, canonical = "::ffff:10.0.0.1"},
    }, function(case)
        local ip = assert(net.ip(case.text))
        test.eq({ip.version, tostring(ip)}, {case.version, case.canonical})
    end)

    test("bad text is invalid", function()
        for _, text in ipairs({"", "256.1.1.1", "1.2.3", "01.2.3.4", "1.2.3.4.5", "::1::", "fe80::1%eth0",
                               "2001:db8::g", " 1.2.3.4"}) do
            local ip, message, code = net.ip(text)
            test.eq({ip, code}, {nil, "invalid"})
            assert(message:find(text, 1, true), message)
        end
        test.raises(function() net.ip(1) end, "string expected")
    end)

    test("equality, order and bytes", function()
        test.eq(net.ip("2001:DB8::1") == net.ip("2001:db8:0::1"), true)
        test.eq(net.ip("10.0.0.1") == net.ip("10.0.0.2"), false)
        test.eq(net.ip("10.0.0.1") < net.ip("10.0.0.2"), true)
        test.eq(net.ip("10.0.0.9") < net.ip("10.0.0.10"), true)
        test.eq(net.ip("1.2.3.4"):bytes(), "\1\2\3\4")
        test.eq(#net.ip("::1"):bytes(), 16)
    end)

    test("classes", function()
        local function classes(text)
            local ip = assert(net.ip(text))
            local found = {}
            for _, name in ipairs({"loopback", "private", "link_local", "multicast", "unspecified", "global"}) do
                if ip["is_" .. name](ip) then found[#found + 1] = name end
            end
            return table.concat(found, " ")
        end
        test.eq({classes("127.0.0.1"), classes("::1"), classes("10.1.2.3"), classes("172.20.0.1"),
                 classes("192.168.0.1"), classes("fd00::1"), classes("169.254.1.1"), classes("fe80::1"),
                 classes("224.0.0.251"), classes("ff02::1"), classes("0.0.0.0"), classes("::"),
                 classes("8.8.8.8"), classes("2606:4700::1111"), classes("192.0.2.1"), classes("2001:db8::1"),
                 classes("::ffff:10.0.0.1")},
                {"loopback", "loopback", "private", "private", "private", "private", "link_local", "link_local",
                 "multicast", "multicast", "unspecified", "unspecified", "global", "global", "", "",
                 "private"})
    end)

    test("networks: parse, normalize, contains", function()
        local lan = assert(net.cidr("192.168.7.9/16"))
        test.eq({tostring(lan), tostring(lan.network), lan.prefix, lan.version},
                {"192.168.0.0/16", "192.168.0.0", 16, 4})
        test.eq({lan:contains("192.168.255.1"), lan:contains(net.ip("192.169.0.1")), lan:contains("::1")},
                {true, false, false})
        test.eq(tostring(lan:broadcast()), "192.168.255.255")
        local v6 = assert(net.cidr("2001:DB8::/32"))
        test.eq({tostring(v6), v6:contains("2001:db8:ffff::1"), v6:contains("2001:db9::")},
                {"2001:db8::/32", true, false})
        test.eq({tostring(net.cidr("0.0.0.0/0")), net.cidr("0.0.0.0/0"):contains("8.8.8.8")}, {"0.0.0.0/0", true})
        test.eq(tostring(net.cidr("10.0.0.1/32")), "10.0.0.1/32")
        for _, text in ipairs({"10.0.0.0", "10.0.0.0/33", "::/129", "10.0.0.0/-1", "10.0.0.0/8x", "x/8"}) do
            test.eq(select(3, net.cidr(text)), "invalid")
        end
    end)
end)

local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- Runs `source` as a program of its own (without @std.async unless it
-- requires it); -> its result.
local function program(source)
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/p.lua", 'local net = require("@std.net")\n' .. source))
    local r = assert(process.run({LUNA, "run", dir .. "/p.lua"}, {timeout = 30}))
    fs.remove(dir, {recursive = true})
    return r
end

local function contains(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end

test.describe("DNS", function()
    test("localhost resolves in a task while the others run", function()
        local ticks = 0
        local ticker = async.spawn(function() while true do async.sleep(0.001) ticks = ticks + 1 end end)
        local addresses = async.spawn(function() return assert(net.resolve("localhost")) end):wait()
        ticker:cancel()
        assert(contains(addresses, "127.0.0.1"), table.concat(addresses, " "))
    end)

    test("literal addresses never reach the resolver; family filters", function()
        test.eq(net.resolve("10.0.0.1"), {"10.0.0.1"})
        test.eq(net.resolve("::FFFF:10.0.0.1"), {"::ffff:10.0.0.1"})
        test.eq({net.resolve("10.0.0.1", {family = "ipv6"})}, {nil, 'net.resolve: "10.0.0.1" is not an ipv6 address',
                                                              "not_found"})
        for _, address in ipairs(assert(net.resolve("localhost", {family = "ipv4"}))) do
            test.eq(assert(net.ip(address)).version, 4)
        end
    end)

    test("names that cannot be valid are invalid without a lookup", function()
        for _, name in ipairs({"", "bad host", ("a"):rep(254), "a..b", "-start.com"}) do
            test.eq(select(3, net.resolve(name)), "invalid")
        end
        test.raises(function() net.resolve("x", {family = "ipx"}) end, "family")
    end)

    test("reverse and hostname", function()
        test.eq(net.reverse("127.0.0.1"), "localhost")
        test.eq(select(3, net.reverse("not an ip")), "invalid")
        local name = net.hostname()
        test.eq({type(name), #name > 0}, {"string", true})
    end)

    test("lookups that time out leave nothing behind", function()
        local function open_fds()
            collectgarbage()
            collectgarbage()
            return #assert(fs.list("/proc/self/fd"))
        end
        local before = open_fds()
        for _ = 1, 40 do net.resolve("localhost", {timeout = 0}) end
        async.sleep(0.3)                          -- the lookups end on their own
        test.eq(open_fds(), before)
    end)

    test("without @std.async the same calls block", function()
        local r = program([[
local addresses = assert(net.resolve("localhost"))
for _, a in ipairs(addresses) do if a == "127.0.0.1" then print("ok") end end
print(package.loaded["@std.async"] == nil)
]])
        test.eq(r.stdout, "ok\ntrue\n")
    end)
end)

-- Whether this system can bind IPv6's loopback.
local HAS_IPV6 = (function()
    local server = net.tcp.listen("::1", 0)
    if server then server:close() end
    return server ~= nil
end)()

-- A TCP server on loopback that runs `handle(conn)` for each connection in
-- a task; -> the server and its port.
local function serve(handle, host)
    local server = assert(net.tcp.listen(host or "127.0.0.1", 0))
    local _, port = server:address()
    async.spawn(function()
        while true do
            local conn = server:accept()
            if not conn then return end
            async.spawn(handle, conn)
        end
    end)
    return server, port
end

local function echo(conn)
    local line = conn:read_line()
    while line do
        conn:write(line .. "\n")
        line = conn:read_line()
    end
    conn:close()
end

test.describe("TCP", function()
    test("a client and a server talk in lines", function()
        local server, port = serve(echo)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        assert(conn:write("hello\nworld\r\n"))
        test.eq({conn:read_line(), conn:read_line()}, {"hello", "world"})
        local host, local_port = conn:local_address()
        test.eq({host, type(local_port), (select(2, conn:remote_address()))}, {"127.0.0.1", "number", port})
        conn:close()
        test.eq(select(3, conn:read_line()), "closed")
        server:close()
    end)

    test("buffered reads mix: read_line, read_exact, read, read_all", function()
        local server, port = serve(function(conn)
            conn:write("line\n12345abc")
            conn:shutdown("write")
            conn:read_all()
            conn:close()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.eq({conn:read_line(), conn:read_exact(3), conn:read(2)}, {"line", "123", "45"})
        test.eq({conn:read_all(), conn:read(), conn:read_line()}, {"abc", nil, nil})
        test.eq({conn:read_exact(1)}, {nil, "net.read_exact: the connection ended", "closed"})
        conn:close()
        server:close()
    end)

    test("half-close: the peer reads to the end and answers", function()
        local server, port = serve(function(conn)
            local all = conn:read_all()
            conn:write(("%d bytes"):format(#all))
            conn:close()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write(("x"):rep(100000))
        conn:shutdown("write")
        test.eq(conn:read_all(), "100000 bytes")
        conn:close()
        server:close()
    end)

    test("a timeout leaves the connection usable", function()
        local go = async.event()
        local server, port = serve(function(conn)
            go:wait()
            conn:write("late\n")
            conn:read_all()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.eq({conn:read_line({timeout = 0.05})}, {nil, "net.read_line: timeout", "timeout"})
        go:set()
        test.eq(conn:read_line({timeout = 5}), "late")
        conn:close()
        server:close()
    end)

    test("limits: a line or a whole read past max is too_long", function()
        local server, port = serve(function(conn)
            conn:write(("x"):rep(100) .. "\n" .. ("y"):rep(100))
            conn:close()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.eq(select(3, conn:read_line({max = 10})), "too_long")
        conn:close()
        local again = assert(net.tcp.connect("127.0.0.1", port))
        test.eq(select(3, again:read_all({max = 50})), "too_long")
        again:close()
        server:close()
    end)

    test("refused, invalid and a write to a peer that left", function()
        local probe = assert(net.tcp.listen("127.0.0.1", 0))
        local _, free_port = probe:address()
        probe:close()
        test.eq(select(3, net.tcp.connect("127.0.0.1", free_port)), "refused")
        test.eq(select(3, net.tcp.connect("bad host", 80)), "invalid")
        test.raises(function() net.tcp.connect("127.0.0.1", 70000) end, "port")
        local server, port = serve(function(conn) conn:close() end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        local ok, _, code
        for _ = 1, 100 do
            ok, _, code = conn:write(("z"):rep(65536))
            if not ok then break end
        end
        test.eq({ok, code == "closed" or code == "reset"}, {nil, true})
        conn:close()
        server:close()
    end)

    test("a hundred clients at once", function()
        local server, port = serve(echo)
        local started = async.now()
        local results = async.group(function(g)
            for i = 1, 100 do
                g:spawn(function()
                    local conn = assert(net.tcp.connect("127.0.0.1", port))
                    conn:write(i .. "\n")
                    local line = conn:read_line()
                    conn:close()
                    return tonumber(line)
                end)
            end
        end)
        test.eq({#results, results[1], results[100]}, {100, 1, 100})
        assert(async.now() - started < 1, async.now() - started)
        server:close()
    end)

    test("a name tries its addresses: localhost reaches an IPv4-only server", function()
        local server, port = serve(echo, "127.0.0.1")
        local conn = assert(net.tcp.connect("localhost", port, {timeout = 5}))
        conn:write("hi\n")
        test.eq(conn:read_line(), "hi")
        conn:close()
        server:close()
    end)

    test("'*' listens on every interface (both families when there is IPv6)", function()
        local server, port = serve(echo, "*")
        local hosts = HAS_IPV6 and {"127.0.0.1", "::1"} or {"127.0.0.1"}
        for _, host in ipairs(hosts) do
            local conn = assert(net.tcp.connect(host, port))
            conn:write(host .. "\n")
            test.eq(conn:read_line(), host)
            conn:close()
        end
        server:close()
    end)

    test("options and lines in the main code", function()
        local server, port = serve(function(conn)
            conn:write("a\nb\nc\n")
            conn:close()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.eq(conn:set({nodelay = true, keepalive = 30}), true)
        local lines = {}
        for line in conn:lines() do lines[#lines + 1] = line end
        test.eq(lines, {"a", "b", "c"})
        conn:close()
        server:close()
    end)

    test("without @std.async: a blocking client, and no SIGPIPE", function()
        local server, port = serve(function(conn)
            local line = conn:read_line()
            conn:write("got " .. line .. "\n")
            conn:close()
        end)
        local r = program(([[
local conn = assert(net.tcp.connect("127.0.0.1", %d))
conn:write("ping\n")
print(conn:read_line())
for _ = 1, 50 do if not conn:write(("z"):rep(65536)) then break end end
print(package.loaded["@std.async"] == nil)
]]):format(port))
        test.eq({r.stdout, r.code}, {"got ping\ntrue\n", 0})
        server:close()
    end)
end)

test.describe("found by review", function()
    -- A server that sends `size` bytes in `piece`-byte writes, then closes.
    local function sender(size, piece, tail)
        return serve(function(conn)
            local sent = 0
            while sent < size do
                local n = math.min(piece, size - sent)
                conn:write(("a"):rep(n))
                sent = sent + n
                async.sleep(0)        -- the reader takes each piece as it comes
            end
            if tail then conn:write(tail) end
            conn:close()
        end)
    end

    test("big reads in small pieces cost linear time", function()
        -- The time of 4 MiB against 1 MiB: about 4 when linear, 16 when
        -- quadratic, whatever the machine's speed (qemu included).
        local function read_exact_time(size)
            local server, port = sender(size, 1400)
            local conn = assert(net.tcp.connect("127.0.0.1", port))
            local started = os.clock()
            test.eq(#assert(conn:read_exact(size)), size)
            local took = os.clock() - started
            conn:close()
            server:close()
            return took
        end
        local function read_line_time(size)
            local server, port = sender(size, 1400, "\n")
            local conn = assert(net.tcp.connect("127.0.0.1", port))
            local started = os.clock()
            test.eq(#assert(conn:read_line({max = 8 * 1024 * 1024})), size)
            local took = os.clock() - started
            conn:close()
            server:close()
            return took
        end
        local mib = 1024 * 1024
        local exact = read_exact_time(4 * mib) / read_exact_time(mib)
        local line = read_line_time(4 * mib) / read_line_time(mib)
        assert(exact < 8 and line < 8, ("read_exact x%.1f, read_line x%.1f"):format(exact, line))
    end)

    test("a reset after a whole number of pieces is a reset, not the end", function()
        local server, port = serve(function(conn)
            conn:write(("r"):rep(2048))
            conn:set({linger = 0})
            conn:close()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        async.sleep(0.05)
        test.eq(select(3, conn:read_all()), "reset")
        conn:close()
        server:close()
    end)

    test("addresses with a NUL byte are invalid", function()
        test.eq(select(3, net.ip("127.0.0.1\0.evil")), "invalid")
        test.eq(net.cidr("10.0.0.0/8"):contains("10.1.2.3\0x"), false)
        test.eq(select(3, net.resolve("127.0.0.1\0x")), "invalid")
    end)

    test("loopback in other forms is not global", function()
        for _, text in ipairs({"::127.0.0.1", "64:ff9b::7f00:1", "2002:7f00:1::", "::ffff:0:7f00:1", "2001::1",
                               "192.88.99.1", "fec0::1"}) do
            test.eq({text, assert(net.ip(text)):is_global()}, {text, false})
        end
    end)

    test("sizes and limits must be whole and positive", function()
        local server, port = sender(10, 10)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.raises(function() conn:read(1.5) end, "size")
        test.raises(function() conn:read_exact(2.5) end, "size")
        test.raises(function() conn:read_line({max = -1}) end, "max")
        test.raises(function() conn:read_all({max = 0.5}) end, "max")
        test.raises(function() net.tcp.connect("127.0.0.1", port, {keepalive = 0.5}) end, "keepalive")
        conn:close()
        server:close()
    end)

    test("two tasks writing at once do not mix their bytes", function()
        local size = 8 * 1024 * 1024
        local got = async.channel(1)
        local server, port = serve(function(conn)
            got:send(conn:read_all())
            conn:close()
        end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        async.group(function(g)
            g:spawn(function() assert(conn:write(("a"):rep(size))) end)
            g:spawn(function() assert(conn:write(("b"):rep(size))) end)
        end)
        conn:shutdown("write")
        local data = got:receive()
        local first = data:sub(1, 1)
        test.eq({#data, data == (first == "a" and ("a"):rep(size) .. ("b"):rep(size) or ("b"):rep(size) .. ("a"):rep(size))},
                {2 * size, true})
        conn:close()
        server:close()
    end)

    test("without @std.async, a signal handler runs while accept waits", function()
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/p.lua", [[
local net = require("@std.net")
local signal = require("@std.signal")
signal.on("TERM", function() print("term") os.exit(0) end)
local server = assert(net.tcp.listen("127.0.0.1", 0))
io.stdout:setvbuf("no")
print("ready")
server:accept()
print("never")
]]))
        local child = assert(process.spawn({LUNA, "run", dir .. "/p.lua"}, {stdout = "pipe"}))
        local lines = child:lines()
        -- Every read with a deadline: a child that never answers fails the
        -- test instead of holding the whole file.
        local function next_line()
            local line, message, code = async.timeout(20, lines)
            if code == "timeout" then child:kill("KILL") error("no line from the child within 20 s", 2) end
            return line, message
        end
        test.eq(next_line(), "ready")
        assert(child:kill("TERM"))
        test.eq(next_line(), "term")
        test.eq(assert(child:wait(5)).code, 0)
        fs.remove(dir, {recursive = true})
    end)
end)

test.describe("Unix", function()
    local DIR = assert(fs.temp_dir())
    test.after_all(function() fs.remove(DIR, {recursive = true}) end)

    local function unix_echo(path)
        local server = assert(net.unix.listen(path))
        async.spawn(function()
            while true do
                local conn = server:accept()
                if not conn then return end
                async.spawn(echo, conn)
            end
        end)
        return server
    end

    test("streams by path: talk, addresses, the file goes with close", function()
        local path = DIR .. "/echo.sock"
        local server = unix_echo(path)
        test.eq(server:address(), path)
        test.eq(assert(fs.stat(path)).type, "socket")
        local conn = assert(net.unix.connect(path))
        conn:write("over unix\n")
        test.eq({conn:read_line(), conn:remote_address()}, {"over unix", path})
        conn:close()
        server:close()
        test.eq(fs.exists(path), false)
    end)

    test("the abstract namespace", function()
        local name = ("@luna-test-%d-%d"):format(os.time(), math.random(1e9))
        local server = unix_echo(name)
        test.eq(server:address(), name)
        local conn = assert(net.unix.connect(name))
        conn:write("abstract\n")
        test.eq(conn:read_line(), "abstract")
        conn:close()
        server:close()
    end)

    test("mode, a stale socket file replaced, anything else left alone", function()
        local path = DIR .. "/mode.sock"
        local server = assert(net.unix.listen(path, {mode = "600"}))
        test.eq(assert(fs.stat(path)).mode, "600")
        server:close()
        -- A server that died without closing leaves its socket file behind.
        local stale = DIR .. "/stale.sock"
        local function leave_stale()
            local r = program(([[
local server = assert(net.unix.listen(%q))
os.exit(0)                                    -- without close: the file stays
]]):format(stale))
            test.eq({r.code, assert(fs.stat(stale)).type}, {0, "socket"})
        end
        leave_stale()
        test.eq(select(3, net.unix.listen(stale, {replace = false})), "address_in_use")
        local again = assert(net.unix.listen(stale))
        again:close()
        local plain = DIR .. "/plain"
        assert(fs.write(plain, "keep me"))
        test.eq(select(3, net.unix.listen(plain)), "address_in_use")
        test.eq(fs.read(plain), "keep me")
        local taken = assert(net.unix.listen(DIR .. "/taken.sock"))
        test.eq(select(3, net.unix.listen(DIR .. "/taken.sock")), "address_in_use")
        taken:close()
    end)

    test("connecting to nothing", function()
        test.eq(select(3, net.unix.connect(DIR .. "/missing.sock")), "not_found")
        test.raises(function() net.unix.connect(("x"):rep(200)) end, "path")
    end)

    test("datagrams: by path, from an unnamed socket, truncated", function()
        local path = DIR .. "/dgram.sock"
        local receiver = assert(net.unix.bind(path))
        local sender = assert(net.unix.bind())
        assert(sender:send_to("hello", path))
        test.eq({receiver:receive_from({timeout = 5})}, {"hello", ""})
        assert(sender:send_to(("x"):rep(100), path))
        test.eq({receiver:receive_from({max = 10, timeout = 5})}, {("x"):rep(10), "", "truncated"})
        test.eq({receiver:receive_from({timeout = 0.05})}, {nil, "net.receive_from: timeout", "timeout"})
        receiver:close()
        sender:close()
        test.eq(fs.exists(path), false)
    end)
end)

test.describe("UDP", function()
    test("datagrams between two sockets, with the sender's address", function()
        local server = assert(net.udp.bind("127.0.0.1", 0))
        local _, port = server:address()
        local client = assert(net.udp.bind("127.0.0.1", 0))
        local _, client_port = client:address()
        assert(client:send_to("ping", "127.0.0.1", port))
        local data, host, from_port = server:receive_from({timeout = 5})
        test.eq({data, host, from_port}, {"ping", "127.0.0.1", client_port})
        assert(server:send_to("pong", host, from_port))
        test.eq((client:receive_from({timeout = 5})), "pong")
        test.eq(select(3, client:receive_from({timeout = 0.05})), "timeout")
        server:close()
        client:close()
    end)

    test("a default peer; a name; truncation", function()
        local server = assert(net.udp.bind("127.0.0.1", 0))
        local _, port = server:address()
        local client = assert(net.udp.connect("localhost", port, {family = "ipv4"}))
        assert(client:send("hello"))
        local _, host, client_port = server:receive_from({timeout = 5})
        assert(server:send_to(("x"):rep(100), host, client_port))
        test.eq({client:receive({max = 10, timeout = 5})}, {("x"):rep(10), "truncated"})
        server:close()
        client:close()
    end)

    test("'*' receives from IPv4 (as IPv4 addresses)", function()
        local server = assert(net.udp.bind("*", 0))
        local _, port = server:address()
        local client = assert(net.udp.bind("127.0.0.1", 0))
        assert(client:send_to("v4", "127.0.0.1", port))
        test.eq({server:receive_from({timeout = 5})}, {"v4", "127.0.0.1", (select(2, client:address()))})
        server:close()
        client:close()
    end)

    test("bad arguments", function()
        test.raises(function() net.udp.bind("127.0.0.1", 70000) end, "port")
        local sock = assert(net.udp.bind("127.0.0.1", 0))
        test.raises(function() sock:send_to("x", "127.0.0.1", 0) end, "port")
        test.raises(function() sock:join("10.0.0.1") end, "multicast")
        sock:close()
    end)

    -- Multicast needs a route for its group; some sandboxes have none.
    local group = "239.255.77.1"
    local MULTICAST = (function()
        local probe = net.udp.bind("0.0.0.0", 0, {reuse_port = true})
        if not probe then return false end
        local ok = probe:join(group, "lo")
        local _, port = probe:address()
        local sender = net.udp.bind("0.0.0.0", 0, {multicast_loop = true, multicast_interface = "lo"})
        local sent = ok and sender and sender:send_to("probe", group, port)
        local got = sent and probe:receive_from({timeout = 0.5})
        probe:close()
        if sender then sender:close() end
        return got == "probe"
    end)()
    local multicast_test = MULTICAST and test or test.skip
    multicast_test("multicast: join, receive, leave (skipped where the system routes no multicast)", function()
        local a = assert(net.udp.bind("0.0.0.0", 0, {reuse_port = true}))
        local _, port = a:address()
        assert(a:join(group, "lo"))
        local sender = assert(net.udp.bind("0.0.0.0", 0, {multicast_loop = true, multicast_interface = "lo",
                                                            multicast_ttl = 1}))
        assert(sender:send_to("to the group", group, port))
        test.eq((a:receive_from({timeout = 5})), "to the group")
        assert(a:leave(group, "lo"))
        assert(sender:send_to("after leaving", group, port))
        test.eq(select(3, a:receive_from({timeout = 0.2})), "timeout")
        a:close()
        sender:close()
        -- A dual-stack socket's options reach its IPv4 datagrams too.
        local dual = assert(net.udp.bind("*", 0, {reuse_port = true, multicast_loop = true,
                                                 multicast_interface = "lo"}))
        local _, dual_port = dual:address()
        assert(dual:join(group, "lo"))
        assert(dual:send_to("to myself", group, dual_port))
        test.eq((dual:receive_from({timeout = 5})), "to myself")
        dual:close()
    end)
end)

test.describe("interfaces", function()
    test("lo is there, up, a loopback, with 127.0.0.1/8", function()
        local lo
        for _, iface in ipairs(net.interfaces()) do
            if iface.name == "lo" then lo = iface end
        end
        assert(lo, "no lo")
        test.eq({lo.up, lo.loopback, contains(lo.addresses, "127.0.0.1/8")}, {true, true, true})
        for _, address in ipairs(lo.addresses) do assert(net.cidr(address), address) end
    end)
end)

test.describe("found by the second review", function()
    local DIR = assert(fs.temp_dir())
    test.after_all(function() fs.remove(DIR, {recursive = true}) end)

    test("close removes its own socket file only", function()
        -- After a chdir, a relative path names another file: left alone.
        local a, b = DIR .. "/a", DIR .. "/b"
        assert(fs.mkdir(a))
        assert(fs.mkdir(b))
        assert(fs.write(b .. "/app.sock", "a regular file"))
        local cwd = env.cwd()
        assert(env.chdir(a))
        local server = assert(net.unix.listen("app.sock"))
        assert(env.chdir(b))
        server:close()
        assert(env.chdir(cwd))
        test.eq({fs.read(b .. "/app.sock"), fs.exists(a .. "/app.sock")}, {"a regular file", false})
        -- A socket another server bound at the path after ours was removed.
        local p = DIR .. "/shared.sock"
        local first = assert(net.unix.listen(p))
        os.remove(p)
        local second = assert(net.unix.listen(p))
        first:close()
        test.eq(assert(fs.stat(p)).type, "socket")
        second:close()
        test.eq(fs.exists(p), false)
    end)

    test("a live socket is never taken over", function()
        local p = DIR .. "/live.sock"
        local server = assert(net.unix.listen(p, {backlog = 1}))
        test.eq(select(3, net.unix.bind(p)), "address_in_use")        -- a datagram probe: wrong type, not stale
        local held = {}
        for _ = 1, 4 do held[#held + 1] = net.unix.connect(p) end       -- fill the backlog
        test.eq(select(3, net.unix.listen(p)), "address_in_use")
        for _, conn in ipairs(held) do if conn then conn:close() end end
        -- The first server still owns the path: what waits in its queue is
        -- accepted, then a new client reaches it.
        local queued = server:accept({timeout = 0.1})
        while queued do queued:close() queued = server:accept({timeout = 0.1}) end
        local conn = assert(net.unix.connect(p))
        local accepted = assert(server:accept({timeout = 5}))
        accepted:close()
        conn:close()
        server:close()
    end)

    test("a write's timeout also covers waiting for another task's write", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))           -- nobody reads: writes block
        local _, port = server:address()
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        local stuck = async.spawn(function() return conn:write(("x"):rep(64 * 1024 * 1024)) end)
        async.sleep(0.05)
        local started = async.now()
        test.eq(select(3, conn:write("y", {timeout = 0.2})), "timeout")
        assert(async.now() - started < 1)
        stuck:cancel()
        pcall(stuck.wait, stuck)
        conn:close()
        server:close()
    end)

    test("datagrams: errors name the call, a big max is an argument error", function()
        local sock = assert(net.udp.bind("127.0.0.1", 0))
        local _, message, code = sock:send_to("x", "bad name", 9)
        test.eq({code, message:find("^net%.send_to") ~= nil}, {"invalid", true})
        test.raises(function() sock:receive_from({max = 32 * 1024 * 1024}) end, "max")
        sock:close()
    end)

    test("a CRLF line of exactly max bytes is not too long", function()
        local server, port = serve(function(conn) conn:write("abcde\r\nabcdef\r\n") conn:close() end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.eq({conn:read_line({max = 5})}, {"abcde"})
        test.eq(select(3, conn:read_line({max = 5})), "too_long")
        conn:close()
        server:close()
    end)
end)

test.describe("inherited sockets", function()
    test("a child serves on a listener passed to it (from_fd)", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/c.lua", [[
local net = require("@std.net")
local s = assert(net.tcp.from_fd(3))
local c = assert(s:accept())
c:write("from the child\n")
c:close()
]]))
        local child = assert(process.spawn({LUNA, "run", dir .. "/c.lua"}, {files = {server:fd()}, stdout = "null"}))
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        test.eq(conn:read_line({timeout = 10}), "from the child")
        test.eq(assert(child:wait(10)).code, 0)
        conn:close()
        server:close()
        fs.remove(dir, {recursive = true})
    end)

    test("what is not a listening socket is refused", function()
        local _, message, code = net.tcp.from_fd(0)
        test.eq(code, "invalid")
        assert(message:find("^net%.tcp%.from_fd: "), message)
        local unix_server = assert(net.unix.listen(assert(fs.temp_dir()) .. "/s.sock"))
        test.eq(select(3, net.tcp.from_fd(unix_server:fd())), "invalid")
        unix_server:close()
    end)
end)

test("a descriptor is taken over once", function()
    local server = assert(net.tcp.listen("127.0.0.1", 0))
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/c.lua", [[
local net = require("@std.net")
local first = assert(net.tcp.from_fd(3))
print(select(3, net.tcp.from_fd(3)))
first:close()
]]))
    local child = assert(process.spawn({LUNA, "run", dir .. "/c.lua"}, {files = {server:fd()}, stdout = "pipe"}))
    test.eq(child:lines()(), "invalid")
    test.eq(assert(child:wait(10)).code, 0)
    server:close()
    fs.remove(dir, {recursive = true})
end)
