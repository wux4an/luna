-- Opens TCP, Unix and UDP sockets, and resolves names and addresses.
--
-- Every function that can fail returns `nil, message, code`. A call that waits,
-- such as a read or an accept, lets other tasks run when [`@std.async`] is
-- loaded, and blocks otherwise. Sockets are in [`tcp`], [`unix`] and [`udp`];
-- [`ip`] and [`cidr`] hold addresses and networks.
--
-- # Examples
--
-- ```lua no-run
-- local server = assert(net.tcp.listen("*", 8080))
-- local conn = assert(server:accept())
-- assert(conn:write("hello\n"))
-- conn:close()
-- ```
--
-- # Topics
--
-- ## Sockets
-- - [`tcp`]
-- - [`unix`]
-- - [`udp`]
--
-- ## Names
-- - [`resolve`]
-- - [`reverse`]
-- - [`hostname`]
--
-- ## Addresses
-- - [`ip`]
-- - [`cidr`]
-- - [`interfaces`]

-- A mixed module: this file is the API; sockets, waits, DNS threads and address
-- conversions are in the native core (src/std/net/native.c, @std.net.native).
-- The specification is internals/specs/std-net.md.
local core = require("@std.net.native")

---@class std.net
local net = {}

local function arg_error(n, func, expected, value)
  error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 3)
end

-- Addresses ---------------------------------------------------------------------

--- An IP address, IPv4 or IPv6, as a value. Make one with [`ip`].
---
--- Addresses compare with `==` and `<`, and `tostring` writes them in the
--- canonical form of RFC 5952.
---
--- # Examples
---
--- ```lua
--- local ip = assert(net.ip("2001:DB8:0::1"))
--- tostring(ip) --> "2001:db8::1"
--- ip.version --> 6
--- ```
---@class std.net.ip
---@field version 4|6 the address family: `4` or `6`
---@field package raw string 4 or 16 bytes
local IP = {}
IP.__index = IP

---@return std.net.ip
local function new_ip(raw)
  local ip = setmetatable({ version = #raw == 4 and 4 or 6, raw = raw }, IP)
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


--- The address as text.
---
--- IPv4 addresses are dotted, IPv6 addresses follow RFC 5952.
---
--- # Examples
---
--- ```lua
--- local ip = assert(net.ip("10.0.0.1"))
--- tostring(ip) --> "10.0.0.1"
--- ```
IP.__tostring = function(self)
  return self.version == 4 and format_v4(self.raw) or format_v6(self.raw)
end

--- Returns `true` when two addresses are the same bytes.
---
--- # Examples
---
--- ```lua
--- local a = assert(net.ip("10.0.0.1"))
--- local b = assert(net.ip("10.0.0.1"))
--- a == b --> true
--- ```
IP.__eq = function(a, b) return a.raw == b.raw end

--- Returns `true` when `a` sorts before `b`.
---
--- An IPv4 address sorts before an IPv6 address; addresses of one family compare byte by byte.
---
--- # Examples
---
--- ```lua
--- local low = assert(net.ip("10.0.0.1"))
--- local high = assert(net.ip("10.0.0.2"))
--- low < high --> true
--- ```
IP.__lt = function(a, b)
  if #a.raw ~= #b.raw then return #a.raw < #b.raw end
  return a.raw < b.raw
end

--- Returns `true` when `a` sorts before `b` or is the same address as `b`.
---
--- # Examples
---
--- ```lua
--- local a = assert(net.ip("10.0.0.1"))
--- local b = assert(net.ip("10.0.0.1"))
--- a <= b --> true
--- ```
IP.__le = function(a, b) return not IP.__lt(b, a) end

--- Returns the address that a text holds, IPv4 or IPv6.
---
--- The text is `"10.0.0.1"`, `"2001:db8::1"`, or an IPv4-mapped IPv6 address such
--- as `"::ffff:10.0.0.1"`.
---
--- # Examples
---
--- ```lua
--- local ip = assert(net.ip("2001:DB8:0::1"))
--- tostring(ip) --> "2001:db8::1"
--- ip.version --> 6
--- ip:is_private() --> false
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text is not an IP address.
---
--- ```lua
--- local ip, message, code = net.ip("not an address")
--- code --> "invalid"
--- ```
---@param text string the address, in text
---@return std.net.ip|nil ip the address
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function net.ip(text)
  if type(text) ~= "string" then arg_error(1, "ip", "string", text) end
  local raw = core.pton(text)
  if not raw then
    return nil, ("net.ip: %q is not an IP address"):format(text), "invalid"
  end
  return new_ip(raw)
end

--- Returns the address as its raw bytes, in network order.
---
--- There are 4 bytes for IPv4 and 16 for IPv6.
---
--- # Examples
---
--- ```lua
--- local ip = assert(net.ip("10.0.0.1"))
--- #ip:bytes() --> 4
--- ip:bytes():byte(1) --> 10
--- ```
---@return string bytes the 4 or 16 bytes of the address
function IP:bytes()
  return self.raw
end

-- Whether the raw address starts with the first `bits` bits of prefix_raw.
local function in_prefix(raw, prefix_raw, bits)
  local whole = math.floor(bits / 8)
  if raw:sub(1, whole) ~= prefix_raw:sub(1, whole) then return false end
  local rest = bits % 8
  if rest == 0 then return true end
  local low = 2 ^ (8 - rest) -- the size of the bits after the prefix
  local a, b = raw:byte(whole + 1), prefix_raw:byte(whole + 1)
  return a - a % low == b - b % low
end

local v4, v6 = core.pton, core.pton

-- Special ranges: {raw prefix, bits}.
local RANGES = {
  loopback = { { v4("127.0.0.0"), 8 }, { v6("::1"), 128 } },
  private = { { v4("10.0.0.0"), 8 }, { v4("172.16.0.0"), 12 }, { v4("192.168.0.0"), 16 }, { v6("fc00::"), 7 } },
  link_local = { { v4("169.254.0.0"), 16 }, { v6("fe80::"), 10 } },
  multicast = { { v4("224.0.0.0"), 4 }, { v6("ff00::"), 8 } },
  unspecified = { { v4("0.0.0.0"), 32 }, { v6("::"), 128 } },
  -- Not global, and none of the above: reserved, shared, documentation, benchmarking.
  reserved = { { v4("0.0.0.0"), 8 }, { v4("100.64.0.0"), 10 }, { v4("192.0.0.0"), 24 }, { v4("192.0.2.0"), 24 },
    { v4("198.18.0.0"), 15 }, { v4("198.51.100.0"), 24 }, { v4("203.0.113.0"), 24 }, { v4("240.0.0.0"), 4 },
    { v6("2001:db8::"), 32 }, { v6("100::"), 64 },
    -- Forms that can carry an IPv4 address (loopback among them) or
    -- are not routed as themselves: IPv4-compatible, NAT64, 6to4,
    -- SIIT, IETF protocol assignments, deprecated site-local, 6to4 relay.
    { v6("::"), 96 }, { v6("64:ff9b::"), 96 }, { v6("64:ff9b:1::"), 48 }, { v6("2002::"), 16 },
    { v6("::ffff:0:0:0"), 96 }, { v6("2001::"), 23 }, { v6("fec0::"), 10 }, { v4("192.88.99.0"), 24 } },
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

--- Returns `true` if the address is a loopback one: `127.0.0.0/8` or `::1`.
---
--- # Examples
---
--- ```lua
--- net.ip("127.0.0.1"):is_loopback() --> true
--- ```
---@return boolean loopback whether the address is a loopback one
function IP:is_loopback() return in_ranges(self, "loopback") end

--- Returns `true` if the address is private: `10/8`, `172.16/12`, `192.168/16` or `fc00::/7`.
---
--- # Examples
---
--- ```lua
--- net.ip("192.168.1.1"):is_private() --> true
--- net.ip("8.8.8.8"):is_private() --> false
--- ```
---@return boolean private whether the address is a private one
function IP:is_private() return in_ranges(self, "private") end

--- Returns `true` if the address is link-local: `169.254/16` or `fe80::/10`.
---
--- # Examples
---
--- ```lua
--- net.ip("169.254.10.1"):is_link_local() --> true
--- ```
---@return boolean link_local whether the address is a link-local one
function IP:is_link_local() return in_ranges(self, "link_local") end

--- Returns `true` if the address is a multicast one: `224/4` or `ff00::/8`.
---
--- # Examples
---
--- ```lua
--- net.ip("224.0.0.1"):is_multicast() --> true
--- ```
---@return boolean multicast whether the address is a multicast one
function IP:is_multicast() return in_ranges(self, "multicast") end

--- Returns `true` if the address is the unspecified one: `0.0.0.0` or `::`.
---
--- # Examples
---
--- ```lua
--- net.ip("0.0.0.0"):is_unspecified() --> true
--- ```
---@return boolean unspecified whether the address is the unspecified one
function IP:is_unspecified() return in_ranges(self, "unspecified") end

--- Returns `true` if the address is reachable on the internet.
---
--- An address is not global when it is in one of the classes of the other
--- `is_*` methods, or in a reserved, shared or documentation range.
---
--- # Examples
---
--- ```lua
--- net.ip("8.8.8.8"):is_global() --> true
--- net.ip("192.168.1.1"):is_global() --> false
--- ```
---@return boolean global whether the address is reachable on the internet
function IP:is_global()
  for _, name in ipairs({ "loopback", "private", "link_local", "multicast", "unspecified", "reserved" }) do
    if in_ranges(self, name) then return false end
  end
  return true
end

--- A network of addresses, IPv4 or IPv6, in CIDR notation. Make one with [`cidr`].
---
--- # Examples
---
--- ```lua
--- local lan = assert(net.cidr("192.168.7.9/16"))
--- tostring(lan.network) --> "192.168.0.0"
--- lan:contains("192.168.4.2") --> true
--- ```
---@class std.net.cidr
---@field network std.net.ip the first address of the network
---@field prefix integer the prefix length, in bits
---@field version 4|6 the address family: `4` or `6`
local CIDR = {}
CIDR.__index = CIDR

--- The network in CIDR notation.
---
--- # Examples
---
--- ```lua
--- local lan = assert(net.cidr("192.168.7.9/16"))
--- tostring(lan) --> "192.168.0.0/16"
--- ```
CIDR.__tostring = function(self)
  return ("%s/%d"):format(tostring(self.network), self.prefix)
end

-- The raw address with its host bits set to `bit` (0 or 1).
local function with_host_bits(raw, prefix, bit)
  local bytes = { raw:byte(1, -1) }
  for i = 1, #bytes do
    local first = (i - 1) * 8
    if first + 8 > prefix then
      local keep = math.max(0, prefix - first) -- leading bits kept
      local low = 2 ^ (8 - keep) -- the host part's size
      local high = bytes[i] - bytes[i] % low
      bytes[i] = bit == 1 and high + low - 1 or high
    end
  end
  return string.char(unpack(bytes))
end

--- Returns the network that a text holds, in CIDR notation, or `nil`.
---
--- The host bits are cleared: `"192.168.7.9/16"` is the network `192.168.0.0/16`.
---
--- # Examples
---
--- ```lua
--- local lan = assert(net.cidr("192.168.0.0/16"))
--- lan:contains("192.168.4.2") --> true
--- lan:contains("10.0.0.1") --> false
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text is not a network, such as `"192.168.0.0/33"`.
---
--- ```lua
--- local lan, message, code = net.cidr("192.168.0.0/33")
--- code --> "invalid"
--- ```
---@param text string the network, such as `192.168.0.0/16` or `2001:db8::/32`
---@return std.net.cidr|nil network the network
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function net.cidr(text)
  if type(text) ~= "string" then arg_error(1, "cidr", "string", text) end
  local address, bits = text:match("^([^/]+)/(%d+)$")
  local raw = address and core.pton(address)
  local prefix = tonumber(bits)
  if not raw or prefix > #raw * 8 then
    return nil, ("net.cidr: %q is not a network (address/prefix)"):format(text), "invalid"
  end
  local network = new_ip(with_host_bits(raw, prefix, 0))
  local cidr = setmetatable({ network = network, prefix = prefix, version = network.version }, CIDR)
  return cidr
end

--- Returns `true` if the network holds an address.
---
--- An address of the other version is never in the network.
---
--- # Examples
---
--- ```lua
--- local lan = assert(net.cidr("192.168.0.0/16"))
--- lan:contains("192.168.4.2") --> true
--- lan:contains(net.ip("2001:db8::1")) --> false
--- ```
---@param ip std.net.ip|string the address, as an `ip` or its text
---@return boolean contained whether the network holds the address
function CIDR:contains(ip)
  if type(ip) == "string" then
    local parsed = net.ip(ip)
    if not parsed then return false end
    ip = parsed
  end
  if getmetatable(ip) ~= IP then arg_error(1, "contains", "an ip or a string", ip) end
  return #ip.raw == #self.network.raw and in_prefix(ip.raw, self.network.raw, self.prefix)
end

--- Returns the broadcast address of an IPv4 network: its last address.
---
--- # Examples
---
--- ```lua
--- local lan = assert(net.cidr("192.168.7.9/16"))
--- tostring(lan:broadcast()) --> "192.168.255.255"
--- ```
---
--- # Raises
---
--- Raises for an IPv6 network, which has no broadcast address.
---@return std.net.ip broadcast the last address of the network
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

local FAMILIES = { ipv4 = 4, ipv6 = 6 }

-- Runs a lookup of the core to its end, waiting for it (and leaving it to
-- finish on its own after a timeout or a cancellation).
local function run_lookup(lookup, timeout, func)
  local ready, message, code = wait({ lookup:fd(), "r" }, timeout, func)
  if not ready then return nil, message, code end
  return lookup:result()
end

---The options of [`resolve`].
---@class std.net.resolve_options
---@field family? "ipv4"|"ipv6" the family to keep; default nil: both families
---@field timeout? number seconds to wait for the lookup; default nil: no limit

--- Returns the addresses of a name, as text, or `nil`.
---
--- A literal address is returned as it is. For a name, the system's resolver
--- answers from `/etc/hosts` and `/etc/resolv.conf`. IPv6 addresses come first,
--- in the order the system gives.
---
--- # Examples
---
--- ```lua
--- net.resolve("127.0.0.1")[1] --> "127.0.0.1"
--- ```
---
--- With a name, which asks the system's resolver:
---
--- ```lua no-run
--- for _, address in ipairs(assert(net.resolve("example.com"))) do print(address) end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the name has no address.
--- - `unreachable`: the resolver cannot be reached.
--- - `timeout`: `opts.timeout` ran out.
--- - `invalid`: the host is neither a name nor an address.
---
--- ```lua no-run
--- local addresses, message, code = net.resolve("no-such-host.invalid")
--- local kind = code --> "not_found"
--- ```
---@param host string a name or a literal address
---@param opts? std.net.resolve_options the family to keep, and the seconds to wait
---@return string[]|nil addresses the addresses, as text
---@return string? message why it failed
---@return string? code a stable code, see Errors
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
    return { tostring(ip) }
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

---The options of the calls that wait, such as [`read`].
---@class std.net.timeout_options
---@field timeout? number seconds to wait; default nil: no limit

--- Returns the name of an address (reverse DNS), or `nil`.
---
--- The system's resolver answers, so the name of `127.0.0.1` depends on
--- `/etc/hosts`.
---
--- # Examples
---
--- ```lua no-run
--- assert(net.reverse("127.0.0.1")) --> "localhost"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the address has no name, with a code as
--- [`resolve`] gives them.
---@param ip std.net.ip|string the address, as an `ip` or its text
---@param opts? std.net.timeout_options the seconds to wait
---@return string|nil name the name of the address
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

--- Returns the name of this machine.
---
--- # Examples
---
--- ```lua
--- type(net.hostname()) --> "string"
--- ```
---@return string name the host name of this machine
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
  local ok, ready, message, code = pcall(wait, { self.sock:fd(), mode }, left(deadline), func, self.api)
  self.waiters = self.waiters - 1
  if self.closed and self.waiters == 0 then self.sock:close() end
  if not ok then error(ready, 0) end
  if self.closed then return nil, ("%s.%s: the socket is closed"):format(self.api or "net", func), "closed" end
  return ready, message, code
end

local IS_WINDOWS = package.config:sub(1, 1) == "\\"

-- `unconnected`: a server or a datagram socket. Windows' shutdown does nothing to those (a listener would go on
-- accepting connections, and nothing would wake what waits on either), so they are closed at once and what waits on
-- them is woken by async._forget; a connection is shut down, as everywhere, and closed when its waiters have left (a
-- TLS context is freed by that close: not under a task that is writing with it).
local function close_socket(self, unconnected)
  if self.closed then return end
  self.closed = true
  if (self.waiters or 0) > 0 and not (IS_WINDOWS and unconnected) then
    self.sock:shutdown("both")
  elseif (self.waiters or 0) > 0 then
    local fd = self.sock:fd()
    self.sock:close()
    local async = package.loaded["@std.async"]
    if async and fd then async._forget(fd) end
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

--- A connection over TCP or a Unix stream: buffered reads, writes that send
--- everything, and waits that a `timeout` bounds.
---
--- The reads take what has arrived, so a method returns as soon as it has
--- something. A `timeout` is in seconds, and it bounds the whole call.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- client:write("ping\n")
--- local peer = assert(server:accept())
--- peer:read_line() --> "ping"
--- client:close()
--- peer:close()
--- server:close()
--- ```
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
  return setmetatable({
    sock = sock,
    kind = kind,
    api = api or "net",
    chunks = {},
    head = 1,
    tail = 0,
    offset = 1,
    size = 0,
  }, Conn)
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

--- Returns up to `n` bytes: what has arrived, waiting for at least one byte.
---
--- It returns `nil` at the end of the data. Without `n`, it reads up to 65536
--- bytes.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("hello")
--- peer:read(5) --> "hello"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the read fails, for example with `timeout`
--- when `opts.timeout` runs out.
---@param n? integer the most bytes to return; 65536 when nil
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return string|nil data the bytes read, or `nil` at the end
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

--- Returns exactly `n` bytes, waiting for them.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("hello world")
--- peer:read_exact(5) --> "hello"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `closed`: the peer ended before `n` bytes arrived.
---@param n integer the number of bytes
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return string|nil data exactly `n` bytes
---@return string? message why it failed
---@return string? code `closed`, see Errors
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

---The options of [`read_line`] and [`lines`].
---@class std.net.read_line_options
---@field timeout? number seconds to wait for each line; default nil: no limit
---@field max? integer the longest line in bytes; default 65536 (64 KiB)

--- Returns the next line, without its `"\n"` or `"\r\n"`.
---
--- The last line may lack its end. The result is `nil` at the end of the data.
--- A line longer than `opts.max` bytes (64 KiB by default) is refused with
--- `too_long`, and then the connection is in the middle of a line: close it.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("one\r\ntwo\n")
--- peer:read_line() --> "one"
--- peer:read_line() --> "two"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `too_long`: the line is longer than `opts.max`.
---@param opts? std.net.read_line_options the seconds to wait, and the longest line in bytes
---@return string|nil line the line, or `nil` at the end of the data
---@return string? message why it failed
---@return string? code `too_long`, see Errors
function Conn:read_line(opts)
  opts = opts or {}
  local max = check_max(opts, "read_line", LINE_MAX)
  local deadline = deadline_of(opts, "read_line")
  while true do
    local through = find_newline(self)
    if through and through - 1 > max + 1 then through = nil end -- too long (a "\r" may follow max)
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

---The options of [`read_all`].
---@class std.net.read_all_options
---@field timeout? number seconds to wait; default nil: no limit
---@field max? integer the most bytes to keep; default 67108864 (64 MiB)

--- Returns everything until the peer closes the connection.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("tail")
--- client:close()
--- peer:read_all() --> "tail"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `too_long`: the data is longer than `opts.max`, which is 64 MiB by default.
---@param opts? std.net.read_all_options the seconds to wait, and the most bytes to keep
---@return string|nil data everything the peer sent
---@return string? message why it failed
---@return string? code `too_long`, see Errors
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

--- Returns an iterator over the lines, as [`read_line`] reads them.
---
--- The iterator raises on an error, instead of returning it. In a task, call
--- it by hand: Lua 5.1 cannot wait inside a `for` iterator.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("a\nb\n")
--- client:close()
--- local lines = {}
--- for line in peer:lines() do lines[#lines + 1] = line end
--- table.concat(lines, ",") --> "a,b"
--- ```
---@param opts? std.net.read_line_options the seconds to wait for each line, and the longest line in bytes
---@return fun(): string? next a function that returns the next line, or `nil` at the end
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

--- Sends all of `data`, waiting until the socket takes it.
---
--- Writes of several tasks go one after the other, never mixed. A broken
--- connection never raises SIGPIPE.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("hello\n") --> true
--- peer:read_line() --> "hello"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `closed`: the connection is closed.
--- - `reset`: the peer closed the connection.
--- - `timeout`: `opts.timeout` ran out before all of `data` was sent.
---@param data string the bytes to send
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return true|nil sent `true` when all of `data` was sent
---@return string? message why it failed
---@return string? code `closed`, `reset` or `timeout`, see Errors
function Conn:write(data, opts)
  if type(data) ~= "string" then arg_error(1, "write", "string", data) end
  local deadline = deadline_of(opts or {}, "write")
  -- Writes from several tasks go one after the other, never mixed; the
  -- wait for the turn counts in the timeout.
  local async = package.loaded["@std.async"]
  if not async then return write(self, data, deadline) end
  ---@private
  self.write_lock = self.write_lock or async.mutex()
  local lock = self.write_lock
  if deadline then
    local ok, message, code = async.timeout(left(deadline), lock.lock, lock)
    if ok == nil and code == "timeout" then return nil, self.api .. ".write: timeout", "timeout" end
    if ok == nil and message then return nil, message, code end
  else
    lock:lock()
  end
  local r = { pcall(write, self, data, deadline) }
  lock:unlock()
  if not r[1] then error(r[2], 0) end
  return r[2], r[3], r[4]
end

--- Shuts down one or both directions of the connection.
---
--- `"write"` ends what this end sends, so the peer reads to the end of the
--- data. `"read"` stops this end from reading, and `"both"` does both. The
--- connection stays open until [`close`].
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- client:write("request")
--- client:shutdown("write") --> true
--- peer:read_all() --> "request"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the socket cannot be shut down.
---@param how "read"|"write"|"both" the direction to shut down
---@return true|nil done `true` when the shutdown is done
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Conn:shutdown(how)
  local ok, message, code = self.sock:shutdown(how)
  if not ok then return failed("shutdown", message, code, self.api) end
  return true
end

--- Closes the connection. Closing it again does nothing.
---
--- A task that waits on the connection gets `closed`.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- client:close()
--- client:close() -- again: nothing
--- ```
function Conn:close()
  close_socket(self)
end

--- Returns this end's address: the host and the port, or the path of a Unix
--- connection.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- client:local_address() --> "127.0.0.1"
--- ```
---@return string|nil host the host, or `nil` when the address cannot be read
---@return integer|string? port the port, or the path of a Unix connection; a message when `host` is `nil`
function Conn:local_address() return address_of(self, "local") end

--- Returns the peer's address: the host and the port, or the path of a Unix
--- connection.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- # local peer = assert(server:accept())
--- peer:remote_address() --> "127.0.0.1"
--- ```
---@return string|nil host the peer's host, or `nil` when the address cannot be read
---@return integer|string? port the peer's port, or the path of a Unix connection; a message when `host` is `nil`
function Conn:remote_address() return address_of(self, "remote") end

local CONN_OPTIONS = { nodelay = true, keepalive = true, linger = true }

---The socket options that [`set`] changes.
---@class std.net.set_options
---@field nodelay? boolean turns off Nagle's algorithm; default nil: unchanged
---@field keepalive? number|false seconds an idle connection waits before a probe, or `false` to turn probes off; default nil: unchanged
---@field linger? number|false seconds a close waits for unsent data, or `false`; default nil: unchanged

--- Sets socket options: `nodelay`, `keepalive` and `linger`.
---
--- `nodelay` (a boolean) turns off Nagle's algorithm, so small writes leave at
--- once. `keepalive` (seconds, or `false` to turn it off) probes an idle
--- connection. `linger` (seconds, or `false`) sets how a close waits for unsent
--- data.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- client:set({nodelay = true}) --> true
--- ```
---@param opts std.net.set_options the options to set
---@return true|nil done `true` when the options are set
---@return string? message why it failed
---@return string? code a stable code, see [`write`]
function Conn:set(opts)
  if type(opts) ~= "table" then arg_error(1, "set", "table", opts) end
  for name, value in pairs(opts) do
    if not CONN_OPTIONS[name] then error(("bad argument #1 to 'set' (unknown option %q)"):format(tostring(name)), 2) end
    local ok, message, code = self.sock:set(name, value)
    if not ok then return failed("set", message, code, self.api) end
  end
  return true
end

--- Returns the descriptor of the socket.
---
--- It is for modules that wrap a connection, such as [`@std.tls`]. Other code
--- closes the connection with `conn:close()`, not with this descriptor.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- type(client:fd()) --> "number"
--- ```
---@return integer fd the descriptor
function Conn:fd() return self.sock:fd() end

-- For @std.tls only (not part of the API): its connections are net
-- connections over a transport, so the two cannot read differently. The name
-- starts with an underscore, which keeps the table out of the docs.
net._internal = {
  -- A connection over `transport` (see new_conn), its messages from `api`.
  ---@package
  conn = function(transport, kind, api) return new_conn(transport, kind, api) end,
  -- The methods of every connection, to extend.
  ---@package
  Conn = Conn,
  -- Waits until `conn`'s descriptor is ready for `mode` ("r" | "w"), up to
  -- `deadline` (of now()): true, or nil, message, code ("closed" if the
  -- connection is closed meanwhile, "timeout").
  ---@package
  wait = function(conn, mode, deadline, func) return socket_wait(conn, mode, deadline, func) end,
  ---@package
  now = core.now,
  -- Takes the socket of `conn` away to wrap it: the connection is then
  -- closed for its own methods. Refused while a task waits on it, and
  -- while bytes it received are unread: they came before the wrapping
  -- (a peer must not slip them in ahead of the handshake).
  ---@package
  take = function(conn, func)
    if getmetatable(conn) ~= Conn then return nil, func .. ": a connection of @std.net expected", "invalid" end
    if conn.closed then return closed_error(func:match("%.(.*)$"), func:match("^(.-)%.")) end
    if (conn.waiters or 0) > 0 then return nil, func .. ": a task is waiting on the connection", "busy" end
    if conn.size > 0 then return nil, func .. ": the connection has unread data", "invalid" end
    conn.closed = true
    return conn.sock, conn.kind
  end,
}

--- A listening server: [`accept`] gives the next connection.
---
--- # Examples
---
--- ```lua no-run
--- local server = assert(net.tcp.listen("127.0.0.1", 8080))
--- local conn = assert(server:accept())
--- assert(conn:write("hello\n"))
--- conn:close()
--- server:close()
--- ```
---@class std.net.server
---@field package sock any the core's socket
---@field package kind "tcp"|"unix"
---@field package path string?
---@field package closed boolean?
---@field package waiters integer?
local Server = {}
Server.__index = Server

--- Waits for the next connection, and returns it.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- # local client = assert(net.tcp.connect("127.0.0.1", port))
--- local conn = assert(server:accept())
--- conn:remote_address() --> "127.0.0.1"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `closed`: the server is closed. A task that waits here gets it when
---   [`close`] runs.
--- - `timeout`: `opts.timeout` ran out before a client came.
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return std.net.conn|nil conn the connection to the client
---@return string? message why it failed
---@return string? code `closed` or `timeout`, see Errors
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

--- Returns the address that the server is bound to: the host and the port, or
--- the path of a Unix server.
---
--- The port is the one that was asked for, or the one the system chose when 0
--- was asked.
---
--- # Examples
---
--- ```lua
--- local server = assert(net.tcp.listen("127.0.0.1", 0))
--- local host, port = server:address()
--- host --> "127.0.0.1"
--- server:close()
--- ```
---@return string|nil host the host, or `nil` when the address cannot be read
---@return integer|string? port the port, or the path of a Unix server; a message when `host` is `nil`
function Server:address() return address_of(self, "local") end

--- Stops listening. Closing it again does nothing.
---
--- A task that waits in `server:accept` gets `closed`.
---
--- # Examples
---
--- ```lua
--- local server = assert(net.tcp.listen("127.0.0.1", 0))
--- server:close()
--- server:accept() --> nil
--- ```
function Server:close()
  close_socket(self, true)
  remove_socket_file(self)
end

--- Returns the descriptor of the listening socket.
---
--- It is for modules that wrap a server, such as [`@std.tls`]. Other code
--- stops the server with `server:close()`, not with this descriptor.
---
--- # Examples
---
--- ```lua
--- local server = assert(net.tcp.listen("127.0.0.1", 0))
--- type(server:fd()) --> "number"
--- server:close()
--- ```
---@return integer fd the descriptor
function Server:fd() return self.sock:fd() end

-- TCP ---------------------------------------------------------------------------

--- The TCP functions: clients, servers, and servers that a process inherited.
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

---The options of [`tcp.connect`].
---@class std.net.tcp.connect_options
---@field timeout? number seconds to wait for the whole call, DNS included; default nil: no limit
---@field nodelay? boolean turns off Nagle's algorithm; default nil: unchanged
---@field keepalive? number|false seconds an idle connection waits before a probe, from 1 to 86400, or `false`; default nil: unchanged

--- Connects to a host and a port, and returns the connection.
---
--- A name's addresses are tried as RFC 8305 says (happy eyeballs). `opts.timeout`
--- bounds the whole call, DNS included.
---
--- # Examples
---
--- ```lua
--- # local server = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = server:address()
--- local conn = assert(net.tcp.connect("127.0.0.1", port, {timeout = 5}))
--- conn:remote_address() --> "127.0.0.1"
--- ```
---
--- With a name, the system's resolver finds the address:
---
--- ```lua no-run
--- local conn = assert(net.tcp.connect("example.com", 80, {timeout = 5}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `refused`: nothing listens on the port.
--- - `timeout`: `opts.timeout` ran out.
--- - `not_found`: the name has no address.
--- - `unreachable`: there is no route to the host.
--- - `invalid`: the host is neither a name nor an address.
---
--- ```lua
--- local conn, message, code = net.tcp.connect("127.0.0.1", 1)
--- code --> "refused"
--- ```
---@param host string a name or an address
---@param port integer the port number
---@param opts? std.net.tcp.connect_options the seconds to wait, and the socket options to set
---@return std.net.conn|nil conn the connection
---@return string? message why it failed
---@return string? code a stable code, see Errors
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
  local addresses, message, code = net.resolve(host, { timeout = left(deadline) })
  if not addresses then return nil, (message:gsub("^net%.resolve", "net." .. func)), code end
  if #addresses == 0 then return nil, ("net.%s: %s has no address"):format(func, host), "not_found" end
  local attempts = {}
  local ok, sock
  ok, sock, message, code = pcall(happy_eyeballs, interleave(addresses), port, deadline, attempts)
  for _, other in ipairs(attempts) do
    if other ~= sock then other:close() end
  end
  if not ok then error(sock, 0) end -- a cancellation: the attempts are closed
  if not sock then return nil, ("net.%s: %s port %d: %s"):format(func, host, port, message), code end
  local conn = new_conn(sock, "tcp")
  local set = {}
  for _, name in ipairs({ "nodelay", "keepalive" }) do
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

---The options of [`tcp.listen`].
---@class std.net.tcp.listen_options
---@field backlog? integer pending connections allowed; default nil: 128
---@field reuse_port? boolean lets several sockets bind the port; default nil: false
---@field v6_only? boolean accepts IPv6 clients only, on an IPv6 address; default nil: false

--- Listens on a host and a port, and returns the server.
---
--- `"*"` as the host listens on every interface, on both families when the
--- system has IPv6. Port 0 asks the system for any free port, and
--- [`server:address`] says which one it chose.
---
--- # Examples
---
--- ```lua
--- local server = assert(net.tcp.listen("127.0.0.1", 0))
--- local _, port = server:address()
--- port > 0 --> true
--- server:close()
--- ```
---
--- ```lua no-run
--- local server = assert(net.tcp.listen("*", 8080))
--- local conn = assert(server:accept())
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `address_in_use`: the port is taken by another socket.
---
--- ```lua
--- # local first = assert(net.tcp.listen("127.0.0.1", 0))
--- # local _, port = first:address()
--- local second, message, code = net.tcp.listen("127.0.0.1", port)
--- code --> "address_in_use"
--- ```
---@param host string the address to listen on, or `*` for every interface
---@param port integer the port number, or 0 for any free port
---@param opts? std.net.tcp.listen_options the pending connections allowed (128 by default), and the socket options
---@return std.net.server|nil server the listening server
---@return string? message why it failed
---@return string? code a stable code, see Errors
function net.tcp.listen(host, port, opts)
  if type(host) ~= "string" then arg_error(1, "listen", "string", host) end
  check_port(port, 2, "listen", 0)
  opts = opts or {}
  local candidates
  if host == "*" then
    candidates = { "::", "0.0.0.0" }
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
        local server = setmetatable({ sock = sock, kind = "tcp" }, Server)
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
  return (setmetatable({ sock = sock, kind = kind }, Server))
end

--- Returns a TCP server over a listening socket that this process inherited.
---
--- The socket comes from a supervisor, such as a `process.spawn` with `files`,
--- or from systemd's `LISTEN_FDS`, which start at 3. The server owns the
--- socket from then on.
---
--- # Examples
---
--- ```lua no-run
--- local server = assert(net.tcp.from_fd(3))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the descriptor is not a listening socket.
---@param fd integer the descriptor of the listening socket
---@return std.net.server? server the server over the socket
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function net.tcp.from_fd(fd)
  return from_fd("tcp", fd, "tcp.from_fd")
end

-- Datagrams ---------------------------------------------------------------------

local DATAGRAM_MAX = 64 * 1024

--- A datagram socket over UDP or a Unix socket: one message per send, one per receive.
---
--- # Examples
---
--- ```lua
--- local receiver = assert(net.udp.bind("127.0.0.1", 0))
--- local _, port = receiver:address()
--- local sender = assert(net.udp.connect("127.0.0.1", port))
--- sender:send("ping") --> true
--- local data, host = receiver:receive_from()
--- data --> "ping"
--- host --> "127.0.0.1"
--- ```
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
  local datagram = setmetatable({ sock = sock, kind = kind, path = path, family = family }, Datagram)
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
  local addresses, message, code = net.resolve(host, {
    family = self.family == "ipv4" and "ipv4" or nil,
    timeout = left(deadline),
  })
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

--- Sends one datagram to a peer, and returns `true`.
---
--- On a Unix socket the peer is a path, and `port` is not used. On UDP the peer
--- is a host and a port.
---
--- # Examples
---
--- ```lua
--- local receiver = assert(net.udp.bind("127.0.0.1", 0))
--- local _, port = receiver:address()
--- local sender = assert(net.udp.bind("127.0.0.1", 0))
--- sender:send_to("hi", "127.0.0.1", port) --> true
--- receiver:receive_from() --> "hi"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the datagram cannot be sent, such as
--- `closed` after the socket is closed.
---@param data string the bytes of the datagram
---@param host string the peer's host or address, or its Unix path
---@param port? integer the peer's port, for UDP
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return true|nil sent `true` when the datagram is sent
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Datagram:send_to(data, host, port, opts)
  if type(data) ~= "string" then arg_error(1, "send_to", "string", data) end
  if self.kind == "unix" then port, opts = nil, port end
  local deadline = deadline_of(opts or {}, "send_to")
  local a, b, code = peer_args(self, host, port, "send_to", deadline)
  if a == nil then return nil, b, code end
  return send_datagram(self, data, "send_to", deadline, a, b)
end

--- Sends one datagram to the peer that `net.udp.connect` gave, and returns
--- `true`.
---
--- # Examples
---
--- ```lua
--- local receiver = assert(net.udp.bind("127.0.0.1", 0))
--- local _, port = receiver:address()
--- local sender = assert(net.udp.connect("127.0.0.1", port))
--- sender:send("ping") --> true
--- receiver:receive_from() --> "ping"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the datagram cannot be sent, such as
--- `closed` after the socket is closed.
---@param data string the bytes of the datagram
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return true|nil sent `true` when the datagram is sent
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

---The options of [`receive_from`] and [`receive`].
---@class std.net.receive_options
---@field timeout? number seconds to wait; default nil: no limit
---@field max? integer the most bytes of a datagram to keep, a longer one is cut; default 65536 (64 KiB)

--- Waits for one datagram, and returns its data and its sender.
---
--- A UDP socket returns the data, the sender's host and the sender's port. A
--- Unix socket returns the data and the sender's path, which is `""` for an
--- unnamed sender. A datagram longer than `opts.max` (64 KiB by default) is cut,
--- and `"truncated"` follows the other results.
---
--- # Examples
---
--- ```lua
--- local receiver = assert(net.udp.bind("127.0.0.1", 0))
--- local _, port = receiver:address()
--- local sender = assert(net.udp.bind("127.0.0.1", 0))
--- sender:send_to("ping", "127.0.0.1", port)
--- local data, host, from_port = receiver:receive_from()
--- data --> "ping"
--- host --> "127.0.0.1"
--- ```
---@param opts? std.net.receive_options the seconds to wait, and the most bytes to keep
---@return string|nil data the datagram
---@return string|integer|nil from the sender's host, or its path on a Unix socket
---@return string|integer|nil port_or_truncated the sender's port on UDP, or `"truncated"` on a cut Unix datagram
---@return string? truncated `"truncated"` when the datagram was cut
function Datagram:receive_from(opts)
  local data, raw, port, truncated = receive_datagram(self, opts, "receive_from")
  if data == nil then return nil, raw, port end
  if self.kind == "unix" then return data, raw, truncated end
  return data, host_text(raw), port, truncated
end

--- Waits for one datagram from the peer that `net.udp.connect` gave, and
--- returns its data.
---
--- `"truncated"` follows the data when the datagram was longer than `opts.max`
--- (64 KiB by default) and was cut.
---
--- # Examples
---
--- ```lua no-run
--- local sock = assert(net.udp.connect("127.0.0.1", 9000))
--- assert(sock:send("ping"))
--- local reply = assert(sock:receive())
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when no datagram can be received, such as
--- `closed` after the socket is closed, or `timeout`.
---@param opts? std.net.receive_options the seconds to wait, and the most bytes to keep
---@return string|nil data the datagram
---@return string? message_or_truncated `"truncated"` when the datagram was cut
---@return string? code a stable code, see Errors
function Datagram:receive(opts)
  local data, raw, port, truncated = receive_datagram(self, opts, "receive")
  if data == nil then return nil, raw, port end
  return data, truncated
end

--- Returns this end's address: the host and the port, or the path of a Unix
--- socket.
---
--- # Examples
---
--- ```lua
--- local sock = assert(net.udp.bind("127.0.0.1", 0))
--- local host = sock:address()
--- host --> "127.0.0.1"
--- sock:close()
--- ```
---@return string|nil host the host, or `nil` when the address cannot be read
---@return integer|string? port the port, or the path of a Unix socket; a message when `host` is `nil`
function Datagram:address() return address_of(self, "local") end

--- Closes the socket, and removes its Unix socket file. Closing it again does
--- nothing.
---
--- # Examples
---
--- ```lua
--- local sock = assert(net.udp.bind("127.0.0.1", 0))
--- sock:close()
--- sock:send_to("x", "127.0.0.1", 9) --> nil
--- ```
function Datagram:close()
  close_socket(self, true)
  remove_socket_file(self)
end

--- Returns the descriptor of the socket.
---
--- It is for modules that wrap a socket. Other code closes it with
--- `sock:close()`, not with this descriptor.
---
--- # Examples
---
--- ```lua
--- local sock = assert(net.udp.bind("127.0.0.1", 0))
--- type(sock:fd()) --> "number"
--- sock:close()
--- ```
---@return integer fd the descriptor
function Datagram:fd() return self.sock:fd() end

-- Unix --------------------------------------------------------------------------

--- The Unix socket functions: streams, servers and datagrams over a path.
net.unix = {}

--- Returns a Unix stream server over a listening socket that this process
--- inherited.
---
--- Closing the server leaves the socket's file alone: the process that bound
--- the socket owns the file.
---
--- # Examples
---
--- ```lua no-run
--- local server = assert(net.unix.from_fd(3))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the descriptor is not a listening Unix
--- socket.
---@param fd integer the descriptor of the listening socket
---@return std.net.server? server the server over the socket
---@return string? message why it failed
---@return string? code a stable code, see Errors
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
  if path:sub(1, 1) == "/" or path:sub(1, 1) == "\\" or path:match("^%a:[/\\]") then return path end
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
  if abstract and IS_WINDOWS then return nil, "the abstract namespace is Linux's", "unsupported" end
  local mask = opts.mode and 63 or nil -- 077: nobody else until chmod
  local ok, message, code = sock:bind(path, nil, mask)
  if not ok and code == "address_in_use" and not abstract and opts.replace ~= false then
    local kind_there, identity = core.file_type(path)
    if kind_there == "socket" then
      -- Nobody listens when a connect is refused, and a connect of the other kind is refused too: a listener of
      -- the other kind answers "wrong type", and BSD's (macOS) refuses a full backlog just as it refuses a dead file.
      -- (a kind the system has no sockets of, Windows' datagrams, has no listener to answer: that is refusal enough)
      local function refused(socket_kind, absent_is_refused)
        local probe = core.socket("unix", socket_kind)
        if not probe and absent_is_refused then return true end
        local live, _, probe_code
        if probe then live, _, probe_code = probe:connect(path) end
        if probe then probe:close() end
        return live == nil and probe_code == "refused"
      end
      if refused(kind) and refused(kind == "stream" and "datagram" or "stream", true)
        and core.unlink_socket(path, identity) then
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

--- Connects to a Unix stream socket, and returns the connection.
---
--- The path is a file name, or `"@name"` for a name in Linux's abstract
--- namespace.
---
--- # Examples
---
--- ```lua
--- local server = assert(net.unix.listen("app.sock"))
--- local client = assert(net.unix.connect("app.sock"))
--- client:write("hi\n") --> true
--- local peer = assert(server:accept())
--- peer:read_line() --> "hi"
--- client:close()
--- peer:close()
--- server:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: no socket is at the path.
--- - `refused`: the server does not accept connections.
--- - `busy`: the server's backlog is full.
---@param path string the socket's file name, or `"@name"`
---@param opts? std.net.timeout_options the seconds to wait; no limit when nil
---@return std.net.conn|nil conn the connection
---@return string? message why it failed
---@return string? code a stable code, see Errors
function net.unix.connect(path, opts)
  check_path(path, 1, "connect")
  local deadline = deadline_of(opts or {}, "connect")
  if IS_WINDOWS and path:sub(1, 1) == "@" then
    return nil, ("net.unix.connect: %s: the abstract namespace is Linux's"):format(path), "unsupported"
  end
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
    -- (Windows answers a path with no file as a refusal)
    if IS_WINDOWS and code == "refused" and not core.file_type(absolute(path)) then
      message, code = "no such file", "not_found"
    end
    return nil, ("net.unix.connect: %s: %s"):format(path, message), code
  end
  return conn
end

---The options of [`unix.listen`].
---@class std.net.unix.listen_options
---@field backlog? integer pending connections allowed; default nil: 128
---@field mode? string the file's permissions in octal, such as `"660"`; default nil: the umask decides
---@field replace? boolean replaces a stale socket file; default nil: true

--- Listens on a Unix stream socket, and returns the server.
---
--- A path is a file: the file is created with the mode `opts.mode`, and
--- [`close`] removes it. A path of `"@name"` is a name in Linux's abstract
--- namespace, with no file. A stale socket file is replaced, unless
--- `opts.replace` is `false`.
---
--- # Examples
---
--- ```lua
--- local server = assert(net.unix.listen("app.sock", {mode = "660"}))
--- server:address() --> "app.sock"
--- server:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the socket cannot be made, for example
--- when a socket file is in the way and `opts.replace` is `false`.
---@param path string the socket's file name, or `"@name"`
---@param opts? std.net.unix.listen_options the pending connections allowed, the file's mode such as `"660"`, and whether a stale file is replaced
---@return std.net.server|nil server the listening server
---@return string? message why it failed
---@return string? code a stable code, see Errors
function net.unix.listen(path, opts)
  check_path(path, 1, "listen")
  opts = opts or {}
  local mode = check_mode(opts.mode, "listen")
  local sock, message, code = core.socket("unix", "stream")
  if not sock then return nil, ("net.unix.listen: %s: %s"):format(path, message), code end
  local file, identity
  file, identity, code = bind_unix(sock, path, "stream", { replace = opts.replace, mode = mode })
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
  local server = setmetatable({ sock = sock, kind = "unix", file = identity and file, identity = identity }, Server)
  return server
end

---The options of [`unix.bind`].
---@class std.net.unix.bind_options
---@field mode? string the file's permissions in octal, such as `"660"`; default nil: the umask decides
---@field replace? boolean replaces a stale socket file; default nil: true

--- Returns a Unix datagram socket, bound to a path or unnamed.
---
--- A socket with no path can send, but nobody can answer it. The path rules
--- are those of [`unix.listen`].
---
--- # Examples
---
--- ```lua
--- local log = assert(net.unix.bind("log.sock"))
--- local sender = assert(net.unix.bind())
--- sender:send_to("line", "log.sock") --> true
--- log:receive_from() --> "line"
--- log:close()
--- sender:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the socket cannot be bound.
---@param path? string the socket's file name, or `"@name"`; unnamed when nil
---@param opts? std.net.unix.bind_options the file's mode such as `"660"`, and whether a stale file is replaced
---@return std.net.datagram|nil socket the datagram socket
---@return string? message why it failed
---@return string? code a stable code, see Errors
function net.unix.bind(path, opts)
  if path ~= nil then check_path(path, 1, "bind") end
  opts = opts or {}
  local mode = check_mode(opts.mode, "bind")
  local sock, message, code = core.socket("unix", "datagram")
  if not sock then return nil, ("net.unix.bind: %s"):format(message), code end
  local file, identity
  if path then
    file, identity, code = bind_unix(sock, path, "datagram", { replace = opts.replace, mode = mode })
    if not file then
      sock:close()
      return nil, ("net.unix.bind: %s: %s"):format(path, identity), code
    end
  end
  local datagram = new_datagram(sock, "unix")
  if type(identity) == "string" then datagram.file, datagram.identity = file, identity end
  return datagram
end

--- Joins a multicast group, and returns `true`.
---
--- Datagrams sent to the group then arrive on this socket. The interface is a
--- name such as `"eth0"`, or the system's choice when it is nil.
---
--- # Examples
---
--- ```lua no-run
--- local sock = assert(net.udp.bind("*", 5353, {reuse_port = true}))
--- assert(sock:join("224.0.0.251")) --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the group cannot be joined.
---@param group string the multicast address
---@param interface? string the interface's name, or nil for the system's choice
---@return true|nil done `true` when the group is joined
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Datagram:join(group, interface)
  return self:membership(group, interface, true, "join")
end

--- Leaves a multicast group that [`join`] joined, and returns `true`.
---
--- # Examples
---
--- ```lua no-run
--- local sock = assert(net.udp.bind("*", 5353, {reuse_port = true}))
--- assert(sock:join("224.0.0.251"))
--- assert(sock:leave("224.0.0.251")) --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the group cannot be left.
---@param group string the multicast address
---@param interface? string the interface's name, or nil for the system's choice
---@return true|nil done `true` when the group is left
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

--- The UDP functions: sockets that are bound, and sockets with a default peer.
net.udp = {}

local UDP_OPTIONS = {
  reuse_port = true,
  broadcast = true,
  multicast_ttl = true,
  multicast_loop = true,
  multicast_interface = true,
}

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

--- Returns a UDP socket bound to a host and a port.
---
--- `"*"` as the host binds every interface, on both families when the system
--- has IPv6. Port 0 asks the system for any free port. The options are
--- `reuse_port`, `broadcast`, `multicast_ttl`, `multicast_loop` and
--- `multicast_interface`.
---
--- # Examples
---
--- ```lua
--- local sock = assert(net.udp.bind("127.0.0.1", 0))
--- local host = sock:address()
--- host --> "127.0.0.1"
--- sock:close()
--- ```
---
--- ```lua no-run
--- local sock = assert(net.udp.bind("*", 5353, {reuse_port = true}))
--- local data, host, port = sock:receive_from()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the socket cannot be bound, such as
--- `address_in_use` when the port is taken.
---@param host string the address to bind, or `*` for every interface
---@param port integer the port number, or 0 for any free port
---@param opts? table the socket options: `reuse_port` and `broadcast` (booleans), `multicast_ttl` (0 to 255 hops), `multicast_loop` (a boolean) and `multicast_interface` (an interface name)
---@return std.net.datagram|nil socket the bound socket
---@return string? message why it failed
---@return string? code a stable code, see Errors
function net.udp.bind(host, port, opts)
  if type(host) ~= "string" then arg_error(1, "bind", "string", host) end
  check_port(port, 2, "bind", 0)
  opts = opts or {}
  local candidates
  if host == "*" then
    candidates = { "::", "0.0.0.0" }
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

--- Returns a UDP socket with a default peer.
---
--- `send` and `receive` talk to the peer, and only its datagrams arrive. The
--- option `family` (`"ipv4"` or `"ipv6"`) picks the address family of a name.
---
--- # Examples
---
--- ```lua
--- local receiver = assert(net.udp.bind("127.0.0.1", 0))
--- local _, port = receiver:address()
--- local sock = assert(net.udp.connect("127.0.0.1", port))
--- sock:send("ping") --> true
--- receiver:receive_from() --> "ping"
--- sock:close()
--- receiver:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the socket cannot be made, such as
--- `not_found` for a name that has no address.
---@param host string the peer's host or address
---@param port integer the peer's port
---@param opts? table the option `family`, for a name: `"ipv4"` or `"ipv6"`
---@return std.net.datagram|nil socket the socket, with its peer set
---@return string? message why it failed
---@return string? code a stable code, see Errors
function net.udp.connect(host, port, opts)
  if type(host) ~= "string" then arg_error(1, "connect", "string", host) end
  check_port(port, 2, "connect", 1)
  opts = opts or {}
  local addresses, message, code = net.resolve(host, { family = opts.family })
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

--- Returns this machine's network interfaces, with their addresses.
---
--- Each address is a network in CIDR notation: `"192.168.1.10/24"` is the
--- address with its prefix length.
---
--- # Examples
---
--- ```lua
--- local loopback = false
--- for _, iface in ipairs(assert(net.interfaces())) do
---   if iface.loopback then loopback = true end
--- end
--- loopback --> true
--- ```
---
--- ```lua no-run
--- for _, iface in ipairs(assert(net.interfaces())) do print(iface.name, iface.addresses[1]) end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the interfaces cannot be read.
---@return {name: string, up: boolean, loopback: boolean, addresses: string[]}[]|nil interfaces each interface: its name, whether it is up and a loopback, and its addresses
---@return string? message why it failed
---@return string? code a stable code, see Errors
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
