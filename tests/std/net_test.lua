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
