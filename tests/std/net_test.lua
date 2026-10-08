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
