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
                {v6("2001:db8::"), 32}, {v6("100::"), 64},
                -- Forms that can carry an IPv4 address (loopback among them) or
                -- are not routed as themselves: IPv4-compatible, NAT64, 6to4,
                -- SIIT, IETF protocol assignments, deprecated site-local, 6to4 relay.
                {v6("::"), 96}, {v6("64:ff9b::"), 96}, {v6("64:ff9b:1::"), 48}, {v6("2002::"), 16},
                {v6("::ffff:0:0:0"), 96}, {v6("2001::"), 23}, {v6("fec0::"), 10}, {v4("192.88.99.0"), 24}},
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

-- Waiting -----------------------------------------------------------------------

-- Waits until one of `list` ({fd, "r" | "w", ...}) is ready, at most
-- `timeout` seconds (nil: no limit): fd, mode, or nil, message, "timeout".
-- With @std.async loaded (never required here: a program without tasks
-- links nothing more) the other tasks run meanwhile; else poll blocks.
-- Messages start with `api` ("net" by default; "tls" for its connections).
local function wait(list, timeout, func, api)
    api = api or "net"
    local async = package.loaded["@std.async"]
    local fd, mode
    if async then
        local message, code
        fd, message, code = async.ready(list, timeout)
        if not fd and code ~= "timeout" then return nil, ("%s.%s: %s"):format(api, func, message), code end
    else
        -- A signal returns from poll so its @std.signal handler runs; then
        -- the wait goes on for the time left.
        local deadline = timeout and core.now() + timeout
        repeat
            fd, mode = core.wait(list, deadline and math.max(0, deadline - core.now()))
        until fd or mode ~= "interrupted"
    end
    if not fd then return nil, ("%s.%s: timeout"):format(api, func), "timeout" end
    return fd, mode
end

local function check_timeout(opts, func)
    local timeout = opts.timeout
    if timeout ~= nil and (type(timeout) ~= "number" or timeout ~= timeout or timeout < 0) then
        error(("bad argument to '%s' (timeout: seconds expected, got %s)"):format(func, tostring(timeout)), 3)
    end
    return timeout
end

-- DNS ---------------------------------------------------------------------------

-- A name the resolver could accept: labels of letters, digits, "-" and "_"
-- (not starting or ending with "-"), at most 63 bytes, 253 in all.
local function valid_name(name)
    if #name == 0 or #name > 253 then return false end
    for label in (name:gsub("%.$", "") .. "."):gmatch("(.-)%.") do
        if #label == 0 or #label > 63 or label:find("[^%w%-_]") or label:find("^%-") or label:find("%-$") then
            return false
        end
    end
    return true
end

local FAMILIES = {ipv4 = 4, ipv6 = 6}

-- Runs a lookup of the core to its end, waiting for it (and leaving it to
-- finish on its own after a timeout or a cancellation).
local function run_lookup(lookup, timeout, func)
    local ready, message, code = wait({lookup:fd(), "r"}, timeout, func)
    if not ready then return nil, message, code end
    return lookup:result()
end

---The addresses of a name, as text (IPv6 first, as the system orders
---them), or `nil, message, code` (`not_found`, `unreachable`, `timeout`,
---`invalid`). The system's resolver answers (`/etc/hosts`,
---`/etc/resolv.conf`); a literal address is returned as it is.
---
---```lua
---for _, address in ipairs(assert(net.resolve("example.com"))) do print(address) end
---```
---@param host string
---@param opts? {family?: "ipv4"|"ipv6", timeout?: number}
---@return string[]|nil addresses
---@return string? message
---@return string? code
function net.resolve(host, opts)
    if type(host) ~= "string" then arg_error(1, "resolve", "string", host) end
    opts = opts or {}
    local timeout = check_timeout(opts, "resolve")
    local family = opts.family
    if family ~= nil and not FAMILIES[family] then
        error(('bad argument #2 to \'resolve\' (family: "ipv4" or "ipv6" expected, got %s)'):format(tostring(family)), 2)
    end
    if host:find("\0", 1, true) then
        return nil, ("net.resolve: %q is not a host name"):format(host), "invalid"
    end
    local literal = core.pton(host)
    if literal then
        local ip = new_ip(literal)
        if family and FAMILIES[family] ~= ip.version then
            return nil, ("net.resolve: %q is not an %s address"):format(host, family), "not_found"
        end
        return {tostring(ip)}
    end
    if not valid_name(host) then
        return nil, ("net.resolve: %q is not a host name"):format(host), "invalid"
    end
    local lookup, message, code = core.resolve(host, family)
    if not lookup then return nil, message, code end
    local found
    found, message, code = run_lookup(lookup, timeout, "resolve")
    if not found then
        if code == "timeout" then return nil, message, code end
        return nil, ("net.resolve: %s: %s"):format(host, message), code
    end
    local addresses = {}
    for i, raw in ipairs(found) do addresses[i] = tostring(new_ip(raw)) end
    return addresses
end

---The name of an address (reverse DNS), or `nil, message, code`.
---
---```lua
---print(net.reverse("127.0.0.1"))   -- localhost
---```
---@param ip std.net.ip|string
---@param opts? {timeout?: number}
---@return string|nil name
---@return string? message
---@return string? code
function net.reverse(ip, opts)
    opts = opts or {}
    local timeout = check_timeout(opts, "reverse")
    if type(ip) == "string" then
        local parsed, message, code = net.ip(ip)
        if not parsed then return nil, message, code end
        ip = parsed
    end
    if getmetatable(ip) ~= IP then arg_error(1, "reverse", "an ip or a string", ip) end
    local lookup, message, code = core.reverse(ip.raw)
    if not lookup then return nil, message, code end
    local name
    name, message, code = run_lookup(lookup, timeout, "reverse")
    if not name and code ~= "timeout" then
        return nil, ("net.reverse: %s: %s"):format(tostring(ip), message), code
    end
    return name, message, code
end

---This machine's name.
---@return string
function net.hostname()
    return assert(core.hostname())
end

-- Connections and servers -------------------------------------------------------

local READ_SIZE = 65536
local LINE_MAX = 64 * 1024
local ALL_MAX = 64 * 1024 * 1024

local function deadline_of(opts, func)
    local timeout = check_timeout(opts, func)
    return timeout and core.now() + timeout
end

local function left(deadline)
    return deadline and math.max(0, deadline - core.now())
end

-- The text of an address the core answered (an IPv4-mapped one as IPv4).
local function host_text(raw)
    if #raw == 16 and raw:sub(1, 12) == MAPPED then return format_v4(raw:sub(13)) end
    return tostring(new_ip(raw))
end

-- What connections and servers share: a socket of the core, and closing it
-- while a task waits on it. epoll forgets a closed descriptor without waking
-- its waiter, so close() shuts the socket down (which wakes it) and that
-- waiter closes it when it returns.
local function socket_wait(self, mode, deadline, func)
    self.waiters = (self.waiters or 0) + 1
    local ok, ready, message, code = pcall(wait, {self.sock:fd(), mode}, left(deadline), func, self.api)
    self.waiters = self.waiters - 1
    if self.closed and self.waiters == 0 then self.sock:close() end
    if not ok then error(ready, 0) end
    if self.closed then return nil, ("%s.%s: the socket is closed"):format(self.api or "net", func), "closed" end
    return ready, message, code
end

local function close_socket(self)
    if self.closed then return end
    self.closed = true
    if (self.waiters or 0) > 0 then
        self.sock:shutdown("both")
    else
        self.sock:close()
    end
end

-- Removes the socket file this object bound, if it is still that file.
local function remove_socket_file(self)
    if self.file and not self.removed then
        self.removed = true
        core.unlink_socket(self.file, self.identity)
    end
end

local function closed_error(func, api)
    return nil, ("%s.%s: the socket is closed"):format(api or "net", func), "closed"
end

-- The core's error, with the call's name.
local function failed(func, message, code, api)
    return nil, ("%s.%s: %s"):format(api or "net", func, message), code
end

local function address_of(self, which)
    local raw, port = self.sock:address(which)
    if raw == nil then return nil, port end
    if self.kind == "unix" then return raw end
    return host_text(raw), port
end

---A connection (TCP or a Unix stream): buffered reads, writes that send
---everything, and every wait bounded by `opts.timeout` (seconds).
---@class std.net.conn
---@field package sock any the core's socket
---@field package kind "tcp"|"unix"
---@field package api string
---@field package closed boolean?
---@field package waiters integer?
local Conn = {}
Conn.__index = Conn

-- `sock` is a socket of the core or a transport with the same methods
-- (@std.tls's): recv(n) and send(data, from) answer data or a count, ""
-- at the end, nil, message, code, or false and the readiness to wait for
-- ("r" if not given to recv, "w" to send). `api` names the module in
-- messages.
local function new_conn(sock, kind, api)
    return setmetatable({sock = sock, kind = kind, api = api or "net",
                         chunks = {}, head = 1, tail = 0, offset = 1, size = 0}, Conn)
end

-- The buffer is a list of the chunks received (head to tail; `offset` in
-- the head chunk), so every byte is copied once whatever the size of the
-- pieces a peer sends. `scan_*` remember how far a line was searched.
local function available(self)
    return self.size
end

local function take(self, n)
    local parts = {}
    self.scan_index = nil
    while n > 0 do
        local chunk = self.chunks[self.head]
        local rest = #chunk - self.offset + 1
        if rest <= n then
            parts[#parts + 1] = self.offset == 1 and chunk or chunk:sub(self.offset)
            self.chunks[self.head] = nil
            self.head, self.offset = self.head + 1, 1
            self.size, n = self.size - rest, n - rest
        else
            parts[#parts + 1] = chunk:sub(self.offset, self.offset + n - 1)
            self.offset = self.offset + n
            self.size, n = self.size - n, 0
        end
    end
    return table.concat(parts)
end

-- How many bytes up to and including the first "\n", or nil; each byte
-- is searched once, however the line arrives.
local function find_newline(self)
    local index = self.scan_index or self.head
    local passed = self.scan_index and self.scan_passed or 0
    local from = self.scan_index and self.scan_from or self.offset
    while index <= self.tail do
        local chunk = self.chunks[index]
        local start = index == self.head and self.offset or 1
        local at = chunk:find("\n", from, true)
        if at then return passed + (at - start) + 1 end
        passed = passed + (#chunk - start + 1)
        index, from = index + 1, 1
    end
    -- Nothing yet: the next search starts at the next chunk to arrive.
    self.scan_index, self.scan_passed, self.scan_from = index, passed, 1
    return nil
end

-- Reads more into the buffer: true, false at the end, or nil, message, code.
local function fill(self, deadline, func)
    while true do
        if self.closed then return closed_error(func, self.api) end
        local data, message, code = self.sock:recv(READ_SIZE)
        if data == false then
            local ready
            ready, message, code = socket_wait(self, message or "r", deadline, func)
            if not ready then return nil, message, code end
        elseif data == nil then
            return failed(func, message, code, self.api)
        elseif data == "" then
            return false
        else
            self.tail = self.tail + 1
            self.chunks[self.tail] = data
            self.size = self.size + #data
            return true
        end
    end
end

local function check_size(n, number, func, lowest)
    if type(n) ~= "number" or n % 1 ~= 0 or n < lowest then
        error(("bad argument #%d to '%s' (size: an integer from %d expected, got %s)"):format(number, func, lowest,
              tostring(n)), 3)
    end
end

local function check_max(opts, func, default)
    local max = opts.max
    if max == nil then return default end
    if type(max) ~= "number" or max % 1 ~= 0 or max < 1 then
        error(("bad argument to '%s' (max: a positive integer expected, got %s)"):format(func, tostring(max)), 3)
    end
    return max
end

---Up to `n` bytes (65536 by default): what has arrived, waiting for at
---least one; `nil` at the end, or `nil, message, code`.
---@param n? integer
---@param opts? {timeout?: number}
---@return string|nil data
---@return string? message
---@return string? code
function Conn:read(n, opts)
    n = n or READ_SIZE
    check_size(n, 1, "read", 1)
    local deadline = deadline_of(opts or {}, "read")
    if available(self) == 0 then
        local more, message, code = fill(self, deadline, "read")
        if more == false then return nil end
        if not more then return nil, message, code end
    end
    return take(self, math.min(n, available(self)))
end

---Exactly `n` bytes; `nil, message, "closed"` if the peer ends first.
---@param n integer
---@param opts? {timeout?: number}
---@return string|nil data
---@return string? message
---@return string? code
function Conn:read_exact(n, opts)
    check_size(n, 1, "read_exact", 0)
    local deadline = deadline_of(opts or {}, "read_exact")
    while available(self) < n do
        local more, message, code = fill(self, deadline, "read_exact")
        if more == false then return nil, self.api .. ".read_exact: the connection ended", "closed" end
        if not more then return nil, message, code end
    end
    return take(self, n)
end

---The next line without `"\n"` or `"\r\n"` (the last one may lack it);
---`nil` at the end; `"too_long"` past `opts.max` bytes (64 KiB): the
---connection is then in the middle of a line, close it.
---@param opts? {timeout?: number, max?: integer}
---@return string|nil line
---@return string? message
---@return string? code
function Conn:read_line(opts)
    opts = opts or {}
    local max = check_max(opts, "read_line", LINE_MAX)
    local deadline = deadline_of(opts, "read_line")
    while true do
        local through = find_newline(self)
        if through and through - 1 > max + 1 then through = nil end   -- too long (a "\r" may follow max)
        if through then
            local line = take(self, through):sub(1, -2)
            if line:sub(-1) == "\r" then line = line:sub(1, -2) end
            if #line > max then
                return nil, ("%s.read_line: a line longer than %d bytes"):format(self.api, max), "too_long"
            end
            return line
        end
        if available(self) > max then
            return nil, ("%s.read_line: a line longer than %d bytes"):format(self.api, max), "too_long"
        end
        local more, message, code = fill(self, deadline, "read_line")
        if more == false then
            if available(self) == 0 then return nil end
            local line = take(self, available(self))
            if line:sub(-1) == "\r" then line = line:sub(1, -2) end
            return line
        end
        if not more then return nil, message, code end
    end
end

---Everything until the peer closes; `"too_long"` past `opts.max` bytes
---(64 MiB).
---@param opts? {timeout?: number, max?: integer}
---@return string|nil data
---@return string? message
---@return string? code
function Conn:read_all(opts)
    opts = opts or {}
    local max = check_max(opts, "read_all", ALL_MAX)
    local deadline = deadline_of(opts, "read_all")
    local chunks, total = {}, 0
    while true do
        if available(self) > 0 then
            total = total + available(self)
            if total > max then
                return nil, ("%s.read_all: more than %d bytes"):format(self.api, max), "too_long"
            end
            chunks[#chunks + 1] = take(self, available(self))
        end
        local more, message, code = fill(self, deadline, "read_all")
        if more == false then return table.concat(chunks) end
        if not more then return nil, message, code end
    end
end

---An iterator of lines (as `read_line`), raising on errors. In a task call
---it by hand: Lua 5.1 cannot wait inside a `for` iterator.
---
---```lua
---for line in conn:lines() do print(line) end
---```
---@param opts? {timeout?: number, max?: integer}
---@return fun(): string?
function Conn:lines(opts)
    return function()
        local line, message = self:read_line(opts)
        if line == nil and message then error(message, 2) end
        return line
    end
end

-- Sends all of data (one writer at a time: Conn:write).
local function write(self, data, deadline)
    local from = 1
    while from <= #data do
        if self.closed then return closed_error("write", self.api) end
        local sent, message, code = self.sock:send(data, from)
        if sent == false then
            local ready
            ready, message, code = socket_wait(self, message or "w", deadline, "write")
            if not ready then return nil, message, code end
        elseif sent == nil then
            return failed("write", message, code, self.api)
        else
            from = from + sent
        end
    end
    return true
end

---Sends all of `data`: `true`, or `nil, message, code` (`closed`, `reset`,
---`timeout`…). Never raises SIGPIPE. Writes of several tasks go one after
---the other.
---@param data string
---@param opts? {timeout?: number}
---@return true|nil sent
---@return string? message
---@return string? code
function Conn:write(data, opts)
    if type(data) ~= "string" then arg_error(1, "write", "string", data) end
    local deadline = deadline_of(opts or {}, "write")
    -- Writes from several tasks go one after the other, never mixed; the
    -- wait for the turn counts in the timeout.
    local async = package.loaded["@std.async"]
    if not async then return write(self, data, deadline) end
    self.write_lock = self.write_lock or async.mutex()
    local lock = self.write_lock
    if deadline then
        local ok, message, code = async.timeout(left(deadline), lock.lock, lock)
        if ok == nil and code == "timeout" then return nil, self.api .. ".write: timeout", "timeout" end
        if ok == nil and message then return nil, message, code end
    else
        lock:lock()
    end
    local r = {pcall(write, self, data, deadline)}
    lock:unlock()
    if not r[1] then error(r[2], 0) end
    return r[2], r[3], r[4]
end

---Half-closes the connection: `"write"` (the peer reads the end),
---`"read"` or `"both"`.
---@param how "read"|"write"|"both"
---@return true|nil done
---@return string? message
---@return string? code
function Conn:shutdown(how)
    local ok, message, code = self.sock:shutdown(how)
    if not ok then return failed("shutdown", message, code, self.api) end
    return true
end

---Closes the connection (again: nothing); a task waiting on it gets
---`"closed"`.
function Conn:close()
    close_socket(self)
end

---This end's address: host and port (a Unix connection: its path).
---@return string|nil host
---@return integer|string? port
function Conn:local_address() return address_of(self, "local") end

---The peer's address: host and port (a Unix connection: its path).
---@return string|nil host
---@return integer|string? port
function Conn:remote_address() return address_of(self, "remote") end

local CONN_OPTIONS = {nodelay = true, keepalive = true, linger = true}

---Sets options: `nodelay` (boolean), `keepalive` (seconds or `false`),
---`linger` (seconds or `false`).
---@param opts {nodelay?: boolean, keepalive?: number|false, linger?: number|false}
---@return true|nil done
---@return string? message
---@return string? code
function Conn:set(opts)
    if type(opts) ~= "table" then arg_error(1, "set", "table", opts) end
    for name, value in pairs(opts) do
        if not CONN_OPTIONS[name] then error(("bad argument #1 to 'set' (unknown option %q)"):format(tostring(name)), 2) end
        local ok, message, code = self.sock:set(name, value)
        if not ok then return failed("set", message, code, self.api) end
    end
    return true
end

---The descriptor, for modules that wrap a connection (@std.tls).
---@return integer
function Conn:fd() return self.sock:fd() end

-- For @std.tls only (not part of the API): its connections are net
-- connections over a transport, so the two cannot read differently.
---@package
net._internal = {
    -- A connection over `transport` (see new_conn), its messages from `api`.
    conn = function(transport, kind, api) return new_conn(transport, kind, api) end,
    -- The methods of every connection, to extend.
    Conn = Conn,
    -- Waits until `conn`'s descriptor is ready for `mode` ("r" | "w"), up to
    -- `deadline` (of now()): true, or nil, message, code ("closed" if the
    -- connection is closed meanwhile, "timeout").
    wait = function(conn, mode, deadline, func) return socket_wait(conn, mode, deadline, func) end,
    now = core.now,
    -- Takes the socket of `conn` away to wrap it: the connection is then
    -- closed for its own methods. Refused while a task waits on it, and
    -- while bytes it received are unread: they came before the wrapping
    -- (a peer must not slip them in ahead of the handshake).
    take = function(conn, func)
        if getmetatable(conn) ~= Conn then return nil, func .. ": a connection of @std.net expected", "invalid" end
        if conn.closed then return closed_error(func:match("%.(.*)$"), func:match("^(.-)%.")) end
        if (conn.waiters or 0) > 0 then return nil, func .. ": a task is waiting on the connection", "busy" end
        if conn.size > 0 then return nil, func .. ": the connection has unread data", "invalid" end
        conn.closed = true
        return conn.sock, conn.kind
    end,
}

---A server: `accept` gives the next connection.
---@class std.net.server
---@field package sock any the core's socket
---@field package kind "tcp"|"unix"
---@field package path string?
---@field package closed boolean?
---@field package waiters integer?
local Server = {}
Server.__index = Server

---The next connection, waiting for it; `nil, message, code`
---(`"closed"` once the server is closed).
---@param opts? {timeout?: number}
---@return std.net.conn|nil conn
---@return string? message
---@return string? code
function Server:accept(opts)
    local deadline = deadline_of(opts or {}, "accept")
    while true do
        if self.closed then return closed_error("accept") end
        local sock, message, code = self.sock:accept()
        if sock == false then
            local ready
            ready, message, code = socket_wait(self, "r", deadline, "accept")
            if not ready then return nil, message, code end
        elseif sock == nil then
            if self.closed then return closed_error("accept") end
            return failed("accept", message, code)
        else
            return (new_conn(sock, self.kind))
        end
    end
end

---The address bound: host and port (port 0 asked for any), or the path.
---@return string|nil host
---@return integer|string? port
function Server:address() return address_of(self, "local") end

---Stops listening (again: nothing); a task waiting in `accept` gets
---`"closed"`.
function Server:close()
    close_socket(self)
    remove_socket_file(self)
end

---The descriptor.
---@return integer
function Server:fd() return self.sock:fd() end

-- TCP ---------------------------------------------------------------------------

net.tcp = {}

local function check_port(port, n, func, lowest)
    if type(port) ~= "number" or port % 1 ~= 0 or port < lowest or port > 65535 then
        error(("bad argument #%d to '%s' (port: an integer from %d to 65535 expected, got %s)"):format(n, func, lowest,
              tostring(port)), 3)
    end
end

-- RFC 8305's order: the families alternate, starting with the first one.
local function interleave(addresses)
    local first = assert(net.ip(addresses[1])).version
    local same, other = {}, {}
    for _, text in ipairs(addresses) do
        local list = assert(net.ip(text)).version == first and same or other
        list[#list + 1] = text
    end
    local order = {}
    for i = 1, math.max(#same, #other) do
        order[#order + 1] = same[i]
        order[#order + 1] = other[i]
    end
    return order
end

local ATTEMPT_DELAY = 0.25

-- Connects to the addresses as RFC 8305 says: the next attempt starts
-- 250 ms after the last if none has answered, at once after a failure; the
-- first to connect wins. -> a socket, or nil, message, code.
local function happy_eyeballs(order, port, deadline, attempts)
    local i, next_at, last_message, last_code = 1, core.now(), "no address", "not_found"
    while true do
        local now = core.now()
        if deadline and now >= deadline then return nil, "timeout", "timeout" end
        if order[i] and now >= next_at then
            local ip = assert(net.ip(order[i]))
            i = i + 1
            local sock, message, code = core.socket(ip.version == 4 and "ipv4" or "ipv6", "stream")
            local r
            if sock then r, message, code = sock:connect(ip.raw, port) end
            if r == true then return sock end
            if r == false then
                attempts[#attempts + 1] = sock
                next_at = now + ATTEMPT_DELAY
            else
                if sock then sock:close() end
                last_message, last_code, next_at = message, code, now
            end
        elseif #attempts == 0 then
            if not order[i] then return nil, last_message, last_code end
        else
            local limit = left(deadline)
            if order[i] then
                local until_next = math.max(0, next_at - now)
                if not limit or until_next < limit then limit = until_next end
            end
            local list = {}
            for _, sock in ipairs(attempts) do
                list[#list + 1] = sock:fd()
                list[#list + 1] = "w"
            end
            local fd, message, code = wait(list, limit, "tcp.connect")
            if not fd and code ~= "timeout" then return nil, message, code end
            for k, sock in ipairs(attempts) do
                if fd and sock:fd() == fd then
                    table.remove(attempts, k)
                    local ok, message, code = sock:connect_result()
                    if ok then return sock end
                    sock:close()
                    last_message, last_code, next_at = message, code, core.now()
                    break
                end
            end
        end
    end
end

---Connects to `host` (a name or an address) on `port`. A name's addresses
---are tried as RFC 8305 says (happy eyeballs); `opts.timeout` bounds the
---whole of it, DNS included. `nil, message, code` (`refused`, `timeout`,
---`not_found`, `unreachable`, `invalid`…).
---
---```lua
---local conn = assert(net.tcp.connect("example.com", 80, {timeout = 5}))
---```
---@param host string
---@param port integer
---@param opts? {timeout?: number, nodelay?: boolean, keepalive?: number|false}
---@return std.net.conn|nil conn
---@return string? message
---@return string? code
function net.tcp.connect(host, port, opts)
    if type(host) ~= "string" then arg_error(1, "connect", "string", host) end
    check_port(port, 2, "connect", 1)
    opts = opts or {}
    if opts.nodelay ~= nil and type(opts.nodelay) ~= "boolean" then
        error("bad argument #3 to 'connect' (nodelay: a boolean expected)", 2)
    end
    local keepalive = opts.keepalive
    if keepalive ~= nil and keepalive ~= false and
        (type(keepalive) ~= "number" or keepalive % 1 ~= 0 or keepalive < 1 or keepalive > 86400) then
        error(("bad argument #3 to 'connect' (keepalive: whole seconds from 1 to 86400 or false expected, got %s)")
              :format(tostring(keepalive)), 2)
    end
    local func = "tcp.connect"
    local deadline = deadline_of(opts, "connect")
    local addresses, message, code = net.resolve(host, {timeout = left(deadline)})
    if not addresses then return nil, (message:gsub("^net%.resolve", "net." .. func)), code end
    if #addresses == 0 then return nil, ("net.%s: %s has no address"):format(func, host), "not_found" end
    local attempts = {}
    local ok, sock
    ok, sock, message, code = pcall(happy_eyeballs, interleave(addresses), port, deadline, attempts)
    for _, other in ipairs(attempts) do
        if other ~= sock then other:close() end
    end
    if not ok then error(sock, 0) end      -- a cancellation: the attempts are closed
    if not sock then return nil, ("net.%s: %s port %d: %s"):format(func, host, port, message), code end
    local conn = new_conn(sock, "tcp")
    local set = {}
    for _, name in ipairs({"nodelay", "keepalive"}) do
        if opts[name] ~= nil then set[name] = opts[name] end
    end
    if next(set) then
        local ok
        ok, message, code = conn:set(set)
        if not ok then
            conn:close()
            return nil, (message:gsub("^net%.set", "net." .. func)), code
        end
    end
    return conn
end

---Listens on `host` (`"*"`: every interface, both families when the system
---has IPv6) and `port` (0: any; `server:address()` says which). Options:
---`backlog` (128), `reuse_port`, `v6_only`.
---
---```lua
---local server = assert(net.tcp.listen("*", 8080))
---local conn = assert(server:accept())
---```
---@param host string
---@param port integer
---@param opts? {backlog?: integer, reuse_port?: boolean, v6_only?: boolean}
---@return std.net.server|nil server
---@return string? message
---@return string? code
function net.tcp.listen(host, port, opts)
    if type(host) ~= "string" then arg_error(1, "listen", "string", host) end
    check_port(port, 2, "listen", 0)
    opts = opts or {}
    local candidates
    if host == "*" then
        candidates = {"::", "0.0.0.0"}
    else
        local addresses, message, code = net.resolve(host)
        if not addresses then return nil, (message:gsub("^net%.resolve", "net.tcp.listen")), code end
        candidates = addresses
    end
    local message, code
    for _, address in ipairs(candidates) do
        local ip = assert(net.ip(address))
        local sock
        sock, message, code = core.socket(ip.version == 4 and "ipv4" or "ipv6", "stream")
        if sock then
            sock:set("reuse_address", true)
            if opts.reuse_port then sock:set("reuse_port", true) end
            if ip.version == 6 then sock:set("v6_only", opts.v6_only == true) end
            local ok
            ok, message, code = sock:bind(ip.raw, port)
            if ok then ok, message, code = sock:listen(opts.backlog) end
            if ok then
                local server = setmetatable({sock = sock, kind = "tcp"}, Server)
                return server
            end
            sock:close()
        end
    end
    return nil, ("net.tcp.listen: %s port %d: %s"):format(host, port, message), code
end

-- A server over an inherited listening descriptor of `kind`.
---@return std.net.server|nil server, string? message, string? code
local function from_fd(kind, fd, func)
    if type(fd) ~= "number" or fd % 1 ~= 0 or fd < 0 then arg_error(1, func, "descriptor", fd) end
    local sock, family, code = core.from_fd(fd)
    if not sock then return nil, ("net.%s: %s"):format(func, (family:gsub("^net: ", ""))), code end
    if (kind == "unix") ~= (family == "unix") then
        sock:close()
        return nil, ("net.%s: descriptor %d is a%s socket"):format(func, fd, family == "unix" and " Unix" or "n IP"),
            "invalid"
    end
    return (setmetatable({sock = sock, kind = kind}, Server))
end

---A TCP server over a listening socket this process inherited (from a
---supervisor's `process.spawn({files = …})`, or systemd's LISTEN_FDS, which
---start at 3). The server owns it from then on.
---
---```lua
---local server = assert(net.tcp.from_fd(3))
---```
---@param fd integer
---@return std.net.server?
---@return string?
---@return string?
function net.tcp.from_fd(fd)
    return from_fd("tcp", fd, "tcp.from_fd")
end

-- Datagrams ---------------------------------------------------------------------

local DATAGRAM_MAX = 64 * 1024

---A datagram socket (UDP or Unix): one message per send, one per receive.
---@class std.net.datagram
---@field package sock any the core's socket
---@field package kind "udp"|"unix"
---@field package family string?
---@field package path string?
---@field package closed boolean?
---@field package waiters integer?
local Datagram = {}
Datagram.__index = Datagram

local function new_datagram(sock, kind, path, family)
    local datagram = setmetatable({sock = sock, kind = kind, path = path, family = family}, Datagram)
    return datagram
end

-- The core's arguments for a peer: a Unix path, or an address and a port
-- (a name resolved to an address of the socket's family).
local function peer_args(self, host, port, func, deadline)
    if self.kind == "unix" then
        if type(host) ~= "string" then arg_error(2, func, "a path", host) end
        return host
    end
    if type(host) ~= "string" then arg_error(2, func, "string", host) end
    if type(port) ~= "number" or port % 1 ~= 0 or port < 1 or port > 65535 then
        error(("bad argument #3 to '%s' (port: an integer from 1 to 65535 expected, got %s)"):format(func,
              tostring(port)), 3)
    end
    -- A dual-stack IPv6 socket reaches IPv4 peers too (as mapped addresses).
    local addresses, message, code = net.resolve(host, {family = self.family == "ipv4" and "ipv4" or nil,
                                                        timeout = left(deadline)})
    if not addresses then return nil, (message:gsub("^net%.resolve", "net." .. func)), code end
    if #addresses == 0 then return nil, ("net.%s: %s has no %s address"):format(func, host, self.family), "not_found" end
    local raw = core.pton(addresses[1])
    if self.family == "ipv6" and #raw == 4 then raw = MAPPED .. raw end
    return raw, port
end

local function send_datagram(self, data, func, deadline, a, b)
    while true do
        if self.closed then return closed_error(func) end
        local sent, message, code
        if a == nil then
            sent, message, code = self.sock:send(data)
        else
            sent, message, code = self.sock:sendto(data, a, b)
        end
        if sent == false then
            local ready
            ready, message, code = socket_wait(self, "w", deadline, func)
            if not ready then return nil, message, code end
        elseif sent == nil then
            return failed(func, message, code)
        else
            return true
        end
    end
end

---Sends one datagram to a peer: `(data, path)` on a Unix socket, `(data,
---host, port)` on UDP. `true`, or `nil, message, code`.
---@param data string
---@param host string a host, an address or a Unix path
---@param port? integer
---@param opts? {timeout?: number}
---@return true|nil sent
---@return string? message
---@return string? code
function Datagram:send_to(data, host, port, opts)
    if type(data) ~= "string" then arg_error(1, "send_to", "string", data) end
    if self.kind == "unix" then port, opts = nil, port end
    local deadline = deadline_of(opts or {}, "send_to")
    local a, b, code = peer_args(self, host, port, "send_to", deadline)
    if a == nil then return nil, b, code end
    return send_datagram(self, data, "send_to", deadline, a, b)
end

---Sends one datagram to the peer given to `connect`.
---@param data string
---@param opts? {timeout?: number}
---@return true|nil sent
---@return string? message
---@return string? code
function Datagram:send(data, opts)
    if type(data) ~= "string" then arg_error(1, "send", "string", data) end
    return send_datagram(self, data, "send", deadline_of(opts or {}, "send"))
end

local function receive_datagram(self, opts, func)
    opts = opts or {}
    local max = check_max(opts, func, DATAGRAM_MAX)
    if max > 16 * 1024 * 1024 then
        error(("bad argument to '%s' (max: at most 16 MiB, got %d)"):format(func, max), 3)
    end
    local deadline = deadline_of(opts, func)
    while true do
        if self.closed then return closed_error(func) end
        local data, raw, port, truncated = self.sock:recvfrom(max)
        if data == false then
            local ready, message, code = socket_wait(self, "r", deadline, func)
            if not ready then return nil, message, code end
        elseif data == nil then
            return failed(func, raw, port)
        else
            return data, raw, port, truncated and "truncated" or nil
        end
    end
end

---Receives one datagram: `data, path` on a Unix socket (`""` from an
---unnamed one), `data, host, port` on UDP, with `"truncated"` after them
---when it was longer than `opts.max` bytes (64 KiB) and was cut.
---@param opts? {timeout?: number, max?: integer}
---@return string|nil data
---@return string|integer|nil from
---@return string|integer|nil port_or_truncated
---@return string? truncated
function Datagram:receive_from(opts)
    local data, raw, port, truncated = receive_datagram(self, opts, "receive_from")
    if data == nil then return nil, raw, port end
    if self.kind == "unix" then return data, raw, truncated end
    return data, host_text(raw), port, truncated
end

---Receives one datagram from the peer given to `connect`: the data (and
---`"truncated"` when it was cut).
---@param opts? {timeout?: number, max?: integer}
---@return string|nil data
---@return string? message_or_truncated
---@return string? code
function Datagram:receive(opts)
    local data, raw, port, truncated = receive_datagram(self, opts, "receive")
    if data == nil then return nil, raw, port end
    return data, truncated
end

---This end's address: a path, or host and port.
---@return string|nil host
---@return integer|string? port
function Datagram:address() return address_of(self, "local") end

---Closes the socket (and removes its Unix socket file).
function Datagram:close()
    close_socket(self)
    remove_socket_file(self)
end

---The descriptor.
---@return integer
function Datagram:fd() return self.sock:fd() end

-- Unix --------------------------------------------------------------------------

net.unix = {}

---A Unix stream server over an inherited listening socket (its file is
---left alone when it closes: the process that bound it owns it).
---@param fd integer
---@return std.net.server?
---@return string?
---@return string?
function net.unix.from_fd(fd)
    return from_fd("unix", fd, "unix.from_fd")
end


local function check_path(path, n, func)
    if type(path) ~= "string" or #path == 0 or #path > 107 or path:find("\0", 1, true) then
        error(("bad argument #%d to '%s' (path: a Unix socket path of 1 to 107 bytes expected, got %s)"):format(n,
              func, type(path) == "string" and ("%d bytes"):format(#path) or type(path)), 3)
    end
end

local function check_mode(mode, func)
    if mode == nil then return nil end
    local bits = type(mode) == "string" and mode:match("^0?[0-7][0-7][0-7]$") and tonumber(mode, 8)
    if not bits then
        error(("bad argument to '%s' (mode: permissions in octal like \"660\" expected, got %s)"):format(func,
              tostring(mode)), 3)
    end
    return bits
end

-- A Unix socket file's absolute path (a relative one names another file
-- after a chdir).
local function absolute(path)
    if path:sub(1, 1) == "/" then return path end
    local cwd = core.getcwd()
    return cwd and cwd .. "/" .. path or path
end

-- Binds a Unix socket to `path`. A socket file nobody listens on (a server
-- that died: a connect is refused) is replaced unless `replace` is false;
-- anything else is left alone ("address_in_use"), and nothing is removed
-- if another took its place meanwhile. The file is created under a umask
-- that keeps it private, then gets `mode`. -> the file's absolute path and
-- identity (nil for an abstract name), or nil, message, code.
local function bind_unix(sock, path, kind, opts)
    local abstract = path:sub(1, 1) == "@"
    local mask = opts.mode and 63 or nil              -- 077: nobody else until chmod
    local ok, message, code = sock:bind(path, nil, mask)
    if not ok and code == "address_in_use" and not abstract and opts.replace ~= false then
        local kind_there, identity = core.file_type(path)
        if kind_there == "socket" then
            local probe = core.socket("unix", kind)
            local live, _, probe_code
            if probe then live, _, probe_code = probe:connect(path) end
            if probe then probe:close() end
            if live == nil and probe_code == "refused" and core.unlink_socket(path, identity) then
                ok, message, code = sock:bind(path, nil, mask)
            end
        end
    end
    if not ok then return nil, message, code end
    if abstract then return true end
    local file = absolute(path)
    local _, identity = core.file_type(file)
    if not identity then return nil, "the socket file is gone", "not_found" end
    if opts.mode then
        ok, message, code = core.chmod_socket(file, identity, opts.mode)
        if not ok then
            core.unlink_socket(file, identity)
            return nil, message, code
        end
    end
    return file, identity
end

---Connects to a Unix stream socket: a path, or `"@name"` in Linux's
---abstract namespace. `nil, message, code` (`not_found`, `refused`,
---`busy`: the server's backlog is full).
---
---```lua
---local conn = assert(net.unix.connect("/run/app.sock"))
---```
---@param path string
---@param opts? {timeout?: number}
---@return std.net.conn|nil conn
---@return string? message
---@return string? code
function net.unix.connect(path, opts)
    check_path(path, 1, "connect")
    local deadline = deadline_of(opts or {}, "connect")
    local sock, message, code = core.socket("unix", "stream")
    if not sock then return nil, ("net.unix.connect: %s: %s"):format(path, message), code end
    local conn = new_conn(sock, "unix")
    local ok
    ok, message, code = sock:connect(path)
    if ok == false then
        ok, message, code = socket_wait(conn, "w", deadline, "unix.connect")
        if ok then ok, message, code = sock:connect_result() end
    end
    if not ok then
        sock:close()
        return nil, ("net.unix.connect: %s: %s"):format(path, message), code
    end
    return conn
end

---Listens on a Unix stream socket: a path (the file is created, gets
---`opts.mode`, and goes with `close`) or `"@name"` (the abstract
---namespace, no file). A stale socket file is replaced unless
---`opts.replace` is false.
---
---```lua
---local server = assert(net.unix.listen("/tmp/app.sock", {mode = "660"}))
---```
---@param path string
---@param opts? {backlog?: integer, mode?: string, replace?: boolean}
---@return std.net.server|nil server
---@return string? message
---@return string? code
function net.unix.listen(path, opts)
    check_path(path, 1, "listen")
    opts = opts or {}
    local mode = check_mode(opts.mode, "listen")
    local sock, message, code = core.socket("unix", "stream")
    if not sock then return nil, ("net.unix.listen: %s: %s"):format(path, message), code end
    local file, identity
    file, identity, code = bind_unix(sock, path, "stream", {replace = opts.replace, mode = mode})
    local ok = file ~= nil
    if ok then
        ok, message, code = sock:listen(opts.backlog)
        if not ok and identity then core.unlink_socket(file, identity) end
    else
        message = identity
    end
    if not ok then
        sock:close()
        return nil, ("net.unix.listen: %s: %s"):format(path, message), code
    end
    local server = setmetatable({sock = sock, kind = "unix", file = identity and file, identity = identity}, Server)
    return server
end

---A Unix datagram socket bound to `path` (or `"@name"`), or unnamed when
---`path` is nil (it can send, but nobody can answer it).
---
---```lua
---local log = assert(net.unix.bind("/tmp/log.sock"))
---local message, from = log:receive_from()
---```
---@param path? string
---@param opts? {mode?: string, replace?: boolean}
---@return std.net.datagram|nil socket
---@return string? message
---@return string? code
function net.unix.bind(path, opts)
    if path ~= nil then check_path(path, 1, "bind") end
    opts = opts or {}
    local mode = check_mode(opts.mode, "bind")
    local sock, message, code = core.socket("unix", "datagram")
    if not sock then return nil, ("net.unix.bind: %s"):format(message), code end
    local file, identity
    if path then
        file, identity, code = bind_unix(sock, path, "datagram", {replace = opts.replace, mode = mode})
        if not file then
            sock:close()
            return nil, ("net.unix.bind: %s: %s"):format(path, identity), code
        end
    end
    local datagram = new_datagram(sock, "unix")
    if type(identity) == "string" then datagram.file, datagram.identity = file, identity end
    return datagram
end

---Joins a multicast group on an interface (a name like `"eth0"`, or the
---system's choice): datagrams sent to it arrive on this socket.
---@param group string
---@param interface? string
---@return true|nil done
---@return string? message
---@return string? code
function Datagram:join(group, interface)
    return self:membership(group, interface, true, "join")
end

---Leaves a multicast group.
---@param group string
---@param interface? string
---@return true|nil done
---@return string? message
---@return string? code
function Datagram:leave(group, interface)
    return self:membership(group, interface, false, "leave")
end

---@package
function Datagram:membership(group, interface, join, func)
    local ip = type(group) == "string" and net.ip(group)
    if self.kind ~= "udp" or not ip or not ip:is_multicast() then
        error(("bad argument #1 to '%s' (a multicast group address expected, got %s)"):format(func, tostring(group)), 3)
    end
    local ok, message, code = self.sock:membership(ip.raw, interface, join)
    if not ok then return failed(func, message, code) end
    return true
end

-- UDP ---------------------------------------------------------------------------

net.udp = {}

local UDP_OPTIONS = {reuse_port = true, broadcast = true, multicast_ttl = true, multicast_loop = true,
                     multicast_interface = true}

local function set_udp_options(sock, opts, func)
    for name, value in pairs(opts) do
        if UDP_OPTIONS[name] then
            local ok, message, code = sock:set(name, value)
            if not ok then return nil, ("net.%s: %s: %s"):format(func, name, message), code end
        elseif name ~= "family" then
            error(("bad argument to '%s' (unknown option %q)"):format(func, tostring(name)), 3)
        end
    end
    return true
end

---A UDP socket bound to `host` (`"*"`: every interface, both families when
---the system has IPv6) and `port` (0: any). Options: `reuse_port`,
---`broadcast`, `multicast_ttl`, `multicast_loop`, `multicast_interface`.
---
---```lua
---local sock = assert(net.udp.bind("*", 5353, {reuse_port = true}))
---local data, host, port = sock:receive_from()
---```
---@param host string
---@param port integer
---@param opts? table
---@return std.net.datagram|nil socket
---@return string? message
---@return string? code
function net.udp.bind(host, port, opts)
    if type(host) ~= "string" then arg_error(1, "bind", "string", host) end
    check_port(port, 2, "bind", 0)
    opts = opts or {}
    local candidates
    if host == "*" then
        candidates = {"::", "0.0.0.0"}
    else
        local addresses, message, code = net.resolve(host)
        if not addresses then return nil, (message:gsub("^net%.resolve", "net.udp.bind")), code end
        candidates = addresses
    end
    local message, code
    for _, address in ipairs(candidates) do
        local ip = assert(net.ip(address))
        local family = ip.version == 4 and "ipv4" or "ipv6"
        local sock
        sock, message, code = core.socket(family, "datagram")
        if sock then
            if family == "ipv6" then sock:set("v6_only", false) end
            local ok
            ok, message, code = set_udp_options(sock, opts, "udp.bind")
            if ok then ok, message, code = sock:bind(ip.raw, port) end
            if ok then return new_datagram(sock, "udp", nil, family) end
            sock:close()
        end
    end
    return nil, ("net.udp.bind: %s port %d: %s"):format(host, port, message), code
end

---A UDP socket with a default peer: `send` and `receive` talk to it (and
---only its datagrams arrive). `opts.family` picks the address family of a
---name.
---
---```lua
---local sock = assert(net.udp.connect("127.0.0.1", 9000))
---sock:send("ping")
---```
---@param host string
---@param port integer
---@param opts? table
---@return std.net.datagram|nil socket
---@return string? message
---@return string? code
function net.udp.connect(host, port, opts)
    if type(host) ~= "string" then arg_error(1, "connect", "string", host) end
    check_port(port, 2, "connect", 1)
    opts = opts or {}
    local addresses, message, code = net.resolve(host, {family = opts.family})
    if not addresses then return nil, (message:gsub("^net%.resolve", "net.udp.connect")), code end
    if #addresses == 0 then return nil, ("net.udp.connect: %s has no address"):format(host), "not_found" end
    local ip = assert(net.ip(addresses[1]))
    local family = ip.version == 4 and "ipv4" or "ipv6"
    local sock
    sock, message, code = core.socket(family, "datagram")
    if not sock then return nil, ("net.udp.connect: %s"):format(message), code end
    local ok
    ok, message, code = set_udp_options(sock, opts, "udp.connect")
    if ok then ok, message, code = sock:connect(ip.raw, port) end
    if not ok then
        sock:close()
        return nil, ("net.udp.connect: %s port %d: %s"):format(host, port, message), code
    end
    return new_datagram(sock, "udp", nil, family)
end

-- Interfaces --------------------------------------------------------------------

---This machine's network interfaces: `{name, up, loopback, addresses}`,
---each address as a network in CIDR notation (`"192.168.1.10/24"`: the
---address and its prefix).
---
---```lua
---for _, iface in ipairs(net.interfaces()) do print(iface.name, iface.addresses[1]) end
---```
---@return {name: string, up: boolean, loopback: boolean, addresses: string[]}[]|nil interfaces
---@return string? message
---@return string? code
function net.interfaces()
    local list, message, code = core.interfaces()
    if not list then return nil, ("net.interfaces: %s"):format(message), code end
    for _, iface in ipairs(list) do
        for i, entry in ipairs(iface.addresses) do
            iface.addresses[i] = ("%s/%d"):format(host_text(entry[1]), entry[2])
        end
    end
    return list
end

return net
