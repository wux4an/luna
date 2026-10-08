-- @std.net: TCP, Unix and UDP sockets, DNS, IP addresses and networks
-- (docs/specs/std-net.md). A mixed module: this file is the API; sockets,
-- waits, DNS threads and address conversions are in the native core
-- (src/std/net/native.c, @std.net.native). Calls that wait go through
-- @std.async when the program loaded it, and block otherwise.
local core = require("@std.net.native")

---@class std.net
local net = {}

local function arg_error(n, func, expected, value)
    error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 3)
end

-- Addresses ---------------------------------------------------------------------

---@class std.net.ip
---@field version 4|6
---@field package raw string 4 or 16 bytes
local IP = {}
IP.__index = IP

---@return std.net.ip
local function new_ip(raw)
    local ip = setmetatable({version = #raw == 4 and 4 or 6, raw = raw}, IP)
    return ip
end

-- The 8 groups of an IPv6 address.
local function groups(raw)
    local g = {}
    for i = 1, 16, 2 do g[#g + 1] = raw:byte(i) * 256 + raw:byte(i + 1) end
    return g
end

local MAPPED = ("\0"):rep(10) .. "\255\255"

local function format_v4(raw)
    return ("%d.%d.%d.%d"):format(raw:byte(1, 4))
end

-- RFC 5952: lowercase, no leading zeros, the longest run of two or more
-- zero groups (the first of equal runs) as "::", IPv4-mapped as dotted.
local function format_v6(raw)
    if raw:sub(1, 12) == MAPPED then return "::ffff:" .. format_v4(raw:sub(13)) end
    local g = groups(raw)
    local best_at, best_len, at, len = 0, 0, 0, 0
    for i = 1, 8 do
        if g[i] == 0 then
            if len == 0 then at = i end
            len = len + 1
            if len > best_len then best_at, best_len = at, len end
        else
            len = 0
        end
    end
    local parts = {}
    for i = 1, 8 do parts[i] = ("%x"):format(g[i]) end
    if best_len < 2 then return table.concat(parts, ":") end
    local head = table.concat(parts, ":", 1, best_at - 1)
    local tail = table.concat(parts, ":", best_at + best_len, 8)
    return head .. "::" .. tail
end

IP.__tostring = function(self)
    return self.version == 4 and format_v4(self.raw) or format_v6(self.raw)
end
IP.__eq = function(a, b) return a.raw == b.raw end
IP.__lt = function(a, b)
    if #a.raw ~= #b.raw then return #a.raw < #b.raw end
    return a.raw < b.raw
end
IP.__le = function(a, b) return not IP.__lt(b, a) end

---An IP address from its text: IPv4 (`"10.0.0.1"`), IPv6 (`"2001:db8::1"`)
---or IPv4-mapped IPv6 (`"::ffff:10.0.0.1"`); `nil, message, "invalid"`
---otherwise. Addresses compare with `==` and `<` and print canonically
---(RFC 5952).
---
---```lua
---local ip = assert(net.ip("2001:DB8:0::1"))
---print(ip, ip.version, ip:is_private())   -- 2001:db8::1   6   false
---```
---@param text string
---@return std.net.ip|nil ip
---@return string? message
---@return string? code
function net.ip(text)
    if type(text) ~= "string" then arg_error(1, "ip", "string", text) end
    local raw = core.pton(text)
    if not raw then
        return nil, ("net.ip: %q is not an IP address"):format(text), "invalid"
    end
    return new_ip(raw)
end

---The address's bytes: 4 (IPv4) or 16 (IPv6), in network order.
---@return string
function IP:bytes()
    return self.raw
end

-- Whether the raw address starts with the first `bits` bits of prefix_raw.
local function in_prefix(raw, prefix_raw, bits)
    local whole = math.floor(bits / 8)
    if raw:sub(1, whole) ~= prefix_raw:sub(1, whole) then return false end
    local rest = bits % 8
    if rest == 0 then return true end
    local low = 2 ^ (8 - rest)       -- the size of the bits after the prefix
    local a, b = raw:byte(whole + 1), prefix_raw:byte(whole + 1)
    return a - a % low == b - b % low
end

local v4, v6 = core.pton, core.pton

-- Special ranges: {raw prefix, bits}.
local RANGES = {
    loopback = {{v4("127.0.0.0"), 8}, {v6("::1"), 128}},
    private = {{v4("10.0.0.0"), 8}, {v4("172.16.0.0"), 12}, {v4("192.168.0.0"), 16}, {v6("fc00::"), 7}},
    link_local = {{v4("169.254.0.0"), 16}, {v6("fe80::"), 10}},
    multicast = {{v4("224.0.0.0"), 4}, {v6("ff00::"), 8}},
    unspecified = {{v4("0.0.0.0"), 32}, {v6("::"), 128}},
    -- Not global, and none of the above: reserved, shared, documentation, benchmarking.
    reserved = {{v4("0.0.0.0"), 8}, {v4("100.64.0.0"), 10}, {v4("192.0.0.0"), 24}, {v4("192.0.2.0"), 24},
                {v4("198.18.0.0"), 15}, {v4("198.51.100.0"), 24}, {v4("203.0.113.0"), 24}, {v4("240.0.0.0"), 4},
                {v6("2001:db8::"), 32}, {v6("100::"), 64}},
}

-- An IPv4-mapped address is classified as its IPv4 address.
local function classified(ip)
    if ip.version == 6 and ip.raw:sub(1, 12) == MAPPED then return ip.raw:sub(13) end
    return ip.raw
end

local function in_ranges(ip, name)
    local raw = classified(ip)
    for _, range in ipairs(RANGES[name]) do
        if #range[1] == #raw and in_prefix(raw, range[1], range[2]) then return true end
    end
    return false
end

---Whether the address is a loopback one (`127.0.0.0/8`, `::1`).
---@return boolean
function IP:is_loopback() return in_ranges(self, "loopback") end

---Whether the address is private (`10/8`, `172.16/12`, `192.168/16`, `fc00::/7`).
---@return boolean
function IP:is_private() return in_ranges(self, "private") end

---Whether the address is link-local (`169.254/16`, `fe80::/10`).
---@return boolean
function IP:is_link_local() return in_ranges(self, "link_local") end

---Whether the address is a multicast one (`224/4`, `ff00::/8`).
---@return boolean
function IP:is_multicast() return in_ranges(self, "multicast") end

---Whether the address is the unspecified one (`0.0.0.0`, `::`).
---@return boolean
function IP:is_unspecified() return in_ranges(self, "unspecified") end

---Whether the address is reachable on the internet: none of the classes
---above, nor reserved, shared or documentation ranges.
---@return boolean
function IP:is_global()
    for _, name in ipairs({"loopback", "private", "link_local", "multicast", "unspecified", "reserved"}) do
        if in_ranges(self, name) then return false end
    end
    return true
end

---@class std.net.cidr
---@field network std.net.ip the first address
---@field prefix integer
---@field version 4|6
local CIDR = {}
CIDR.__index = CIDR

CIDR.__tostring = function(self)
    return ("%s/%d"):format(tostring(self.network), self.prefix)
end

-- The raw address with its host bits set to `bit` (0 or 1).
local function with_host_bits(raw, prefix, bit)
    local bytes = {raw:byte(1, -1)}
    for i = 1, #bytes do
        local first = (i - 1) * 8
        if first + 8 > prefix then
            local keep = math.max(0, prefix - first)        -- leading bits kept
            local low = 2 ^ (8 - keep)                      -- the host part's size
            local high = bytes[i] - bytes[i] % low
            bytes[i] = bit == 1 and high + low - 1 or high
        end
    end
    return string.char(unpack(bytes))
end

---A network from its text (`"192.168.0.0/16"`, `"2001:db8::/32"`); host
---bits are cleared (`"192.168.7.9/16"` is `192.168.0.0/16`). `nil, message,
---"invalid"` for anything else.
---
---```lua
---local lan = assert(net.cidr("192.168.0.0/16"))
---print(lan:contains("192.168.4.2"))   -- true
---```
---@param text string
---@return std.net.cidr|nil network
---@return string? message
---@return string? code
function net.cidr(text)
    if type(text) ~= "string" then arg_error(1, "cidr", "string", text) end
    local address, bits = text:match("^([^/]+)/(%d+)$")
    local raw = address and core.pton(address)
    local prefix = tonumber(bits)
    if not raw or prefix > #raw * 8 then
        return nil, ("net.cidr: %q is not a network (address/prefix)"):format(text), "invalid"
    end
    local network = new_ip(with_host_bits(raw, prefix, 0))
    local cidr = setmetatable({network = network, prefix = prefix, version = network.version}, CIDR)
    return cidr
end

---Whether the network holds the address (an `ip` or its text); an address
---of the other version never is.
---@param ip std.net.ip|string
---@return boolean
function CIDR:contains(ip)
    if type(ip) == "string" then
        local parsed = net.ip(ip)
        if not parsed then return false end
        ip = parsed
    end
    if getmetatable(ip) ~= IP then arg_error(1, "contains", "an ip or a string", ip) end
    return #ip.raw == #self.network.raw and in_prefix(ip.raw, self.network.raw, self.prefix)
end

---The IPv4 network's broadcast address (its last one).
---@return std.net.ip
function CIDR:broadcast()
    if self.version ~= 4 then error("net.cidr: IPv6 networks have no broadcast address", 2) end
    return new_ip(with_host_bits(self.network.raw, self.prefix, 1))
end

return net
