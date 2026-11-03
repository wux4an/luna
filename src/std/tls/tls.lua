-- TLS 1.2 and 1.3 clients and servers, with the safety of a browser by default.
--
-- Certificates and names are always verified against the system's roots,
-- unless a call sets `insecure = true`. A TLS connection reads and writes as a
-- [`@std.net`] connection does, and waits through [`@std.async`] when it is
-- loaded. [`connect`] is the client, [`listen`] makes a server, and [`wrap`]
-- secures a connection that exists, such as one after STARTTLS.
--
-- # Examples
--
-- ```lua no-run
-- local conn = assert(tls.connect("example.com", 443, {alpn = {"http/1.1"}, timeout = 10}))
-- assert(conn:write("GET / HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n"))
-- print(conn:read_line())
-- conn:close()
-- ```
--
-- # Topics
--
-- ## Clients
-- - [`connect`]
-- - [`wrap`]
--
-- ## Servers
-- - [`listen`]
-- - [`server`]
-- - [`server_config`]
--
-- ## Certificates
-- - [`certificate`]
-- - [`certificate_info`]
-- - [`csr`]
-- - [`csr_info`]

-- The TLS part of @std.crypto's core (Mbed TLS over the same TF-PSA-Crypto,
-- @std.crypto.native.tls) does the handshake; a TLS connection is a net
-- connection over a TLS transport (internals/specs/std-tls.md).
-- The internals of @std.net (net._internal) are package-only there: this module
-- is their other user, so LuaLS's invisible-field warning is silenced for the file.
---@diagnostic disable: invisible
local crypto_core = require("@std.crypto.native")
local core = require("@std.crypto.native.tls")
local fs = require("@std.fs")
local net = require("@std.net")

local internal = net._internal

-- A client that never finishes its handshake must not hold a server forever.
local HANDSHAKE_TIMEOUT = 10

---@class std.tls
local tls = {}

-- Checking options ------------------------------------------------------------------

local function bad(func, message, level)
  error(("bad argument to '%s' (%s)"):format(func, message), (level or 2) + 1)
end

local function check_options(opts, allowed, func)
  if opts == nil then return {} end
  if type(opts) ~= "table" then bad(func, "options: a table expected, got " .. type(opts), 2) end
  for key in pairs(opts) do
    if not allowed[key] then bad(func, ("unknown option '%s'"):format(tostring(key)), 2) end
  end
  return opts
end

local function set(...)
  local t = {}
  for _, name in ipairs({ ... }) do t[name] = true end
  return t
end

local CLIENT = set("hostname", "ca", "cert", "key", "password", "pin", "alpn", "versions", "session", "timeout",
  "insecure")
local SERVER = set("cert", "key", "password", "certs", "alpn_certs", "client_auth", "alpn", "versions", "tickets",
  "timeout")
local LISTEN = set("backlog", "reuse_port", "v6_only")

local function check_timeout(timeout, func)
  if timeout ~= nil and (type(timeout) ~= "number" or timeout ~= timeout or timeout < 0) then
    bad(func, "timeout: seconds expected, got " .. tostring(timeout), 3)
  end
  return timeout
end

local VERSIONS = { ["1.2"] = 1, ["1.3"] = 2 }

local function check_versions(versions, func)
  if versions == nil then return "1.2", "1.3" end
  if type(versions) ~= "table" then bad(func, "versions: a table expected", 3) end
  for key in pairs(versions) do
    if key ~= "min" and key ~= "max" then bad(func, ("versions: unknown key '%s'"):format(tostring(key)), 3) end
  end
  local min, max = versions.min or "1.2", versions.max or "1.3"
  if not VERSIONS[min] or not VERSIONS[max] then bad(func, 'versions: "1.2" or "1.3" expected', 3) end
  if VERSIONS[min] > VERSIONS[max] then bad(func, "versions: min is above max", 3) end
  return min, max
end

local function check_alpn(alpn, func)
  if alpn == nil then return nil end
  if type(alpn) ~= "table" or #alpn == 0 then bad(func, "alpn: a list of protocol names expected", 3) end
  for _, protocol in ipairs(alpn) do
    if type(protocol) ~= "string" or #protocol == 0 or #protocol > 255 then
      bad(func, "alpn: names of 1 to 255 bytes expected", 3)
    end
  end
  return alpn
end

-- A list of strings from a string or a list.
local function list_of(value, what, func)
  if type(value) == "string" then return { value } end
  if type(value) ~= "table" or #value == 0 then bad(func, what .. ": a string or a list of strings expected", 3) end
  for _, item in ipairs(value) do
    if type(item) ~= "string" then bad(func, what .. ": a string or a list of strings expected", 3) end
  end
  return value
end

local function check_pins(pin, func)
  if pin == nil then return nil end
  local pins = list_of(pin, "pin", func)
  for _, p in ipairs(pins) do
    if not p:match("^sha256/[%w+/]+=*$") or #p ~= 51 then
      bad(func, ('pin: "sha256/" and the base64 of a SHA-256 expected, got %q'):format(p), 3)
    end
  end
  return pins
end

-- Certificates and keys ----------------------------------------------------------

-- PEM text as given, or the contents of the file it names.
local function material(value, what, func)
  if value:find("-----BEGIN", 1, true) then return value end
  local data, message, code = fs.read(value)
  if not data then
    return nil, ("tls.%s: %s: %s"):format(func, what, (message:gsub("^fs%.read: ", ""))), code
  end
  return data
end

local function materials(values, what, func)
  local list = {}
  for i, value in ipairs(values) do
    local data, message, code = material(value, what, func)
    if not data then return nil, message, code end
    list[i] = data
  end
  return list
end

-- An identity for the core: {chain = {pem}, key = pem, password, name, alpn}.
local function identity(entry, name, func, where, alpn)
  if type(entry.cert) ~= "string" or type(entry.key) ~= "string" then
    bad(func, where .. ": cert and key expected (paths or PEM text)", 3)
  end
  if entry.password ~= nil and type(entry.password) ~= "string" then
    bad(func, where .. ": password: a string expected",
      3)
  end
  local chain, message, code = material(entry.cert, "cert", func)
  if not chain then return nil, message, code end
  local key
  key, message, code = material(entry.key, "key", func)
  if not key then return nil, message, code end
  return { chain = { chain }, key = key, password = entry.password, name = name, alpn = alpn }
end

local function hex(raw)
  return (raw:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

-- The core's error, with the call's name.
local function renamed(message, func)
  return (message:gsub("^tls[%w_.]*:", "tls." .. func .. ":"))
end

local warned = false

-- Configurations -----------------------------------------------------------------

-- A client configuration for the core: config, or nil, message, code.
local function client_config(opts, func)
  local spec = { server = false, insecure = opts.insecure == true, alpn = check_alpn(opts.alpn, func) }
  if opts.insecure ~= nil and type(opts.insecure) ~= "boolean" then bad(func, "insecure: a boolean expected", 2) end
  spec.min, spec.max = check_versions(opts.versions, func)
  local message, code
  if opts.ca ~= nil then
    spec.ca, message, code = materials(list_of(opts.ca, "ca", func), "ca", func)
    if not spec.ca then return nil, message, code end
  end
  if opts.cert ~= nil or opts.key ~= nil then
    local id
    id, message, code = identity(opts, nil, func, "client certificate")
    if not id then return nil, message, code end
    spec.identities = { id }
  end
  if spec.insecure and not warned then
    warned = true
    io.stderr:write("warning: @std.tls: insecure = true: the server's certificate is not verified\n")
  end
  local config
  config, message, code = core.config(spec)
  if not config then return nil, renamed(message, func), code end
  -- What a session is valid under: resuming skips the certificate, so a
  -- session made under other roots, another client certificate or other
  -- pins (or none: insecure makes no session) must not be resumed.
  if not spec.insecure then
    local pins = {}
    for i, pin in ipairs(opts.pins or {}) do pins[i] = pin end
    table.sort(pins)
    local parts = { "ca", spec.ca and table.concat(spec.ca, "\0") or "system", "cert",
      spec.identities and spec.identities[1].chain[1] or "", "pins", table.concat(pins, " ") }
    opts.trust = hex(crypto_core.hash("sha256", table.concat(parts, "\0\0")))
  end
  return config
end

--- A server configuration, made once and shared by every connection it accepts.
---
--- # Examples
---
--- ```lua no-run
--- # local raw ---@type std.net.conn
--- local config = assert(tls.server_config({cert = "cert.pem", key = "key.pem"}))
--- local secure = assert(tls.wrap(raw, config))
--- ```
---@class std.tls.server_config
---@field package core userdata
---@field package timeout number?
local ServerConfig = {}
ServerConfig.__index = ServerConfig

---@return std.tls.server_config|nil config, string? message, string? code
local function server_config(opts, func)
  local spec = { server = true, alpn = check_alpn(opts.alpn, func) }
  spec.min, spec.max = check_versions(opts.versions, func)
  if opts.tickets ~= nil and type(opts.tickets) ~= "boolean" then bad(func, "tickets: a boolean expected", 2) end
  -- A TLS 1.3 ticket resumes without the client's certificate: with
  -- client_auth, tickets are off unless asked for.
  if opts.tickets == nil then spec.tickets = opts.client_auth == nil else spec.tickets = opts.tickets end
  local timeout = check_timeout(opts.timeout, func)
  local ids = {}
  local message, code
  if opts.cert ~= nil or opts.key ~= nil then
    local id
    id, message, code = identity(opts, nil, func, "cert")
    if not id then return nil, message, code end
    ids[1] = id
  end
  if opts.certs ~= nil then
    if type(opts.certs) ~= "table" then bad(func, "certs: a table of host = {cert, key} expected", 2) end
    local names = {}
    for name in pairs(opts.certs) do
      if type(name) ~= "string" or not name:match("^[%w*][%w.%-]*$") or name:find("*", 2, true) or
        (name:sub(1, 1) == "*" and name:sub(2, 2) ~= ".") then
        bad(func, ("certs: %q is not a host name or a *. wildcard"):format(tostring(name)), 2)
      end
      names[#names + 1] = name
    end
    table.sort(names)
    for _, name in ipairs(names) do
      local entry = opts.certs[name]
      if type(entry) ~= "table" then bad(func, ("certs[%q]: a table {cert, key} expected"):format(name), 2) end
      local id
      id, message, code = identity(entry, name, func, ("certs[%q]"):format(name))
      if not id then return nil, message, code end
      ids[#ids + 1] = id
    end
  end
  if #ids == 0 then bad(func, "a certificate expected (cert and key, or certs)", 2) end
  if opts.alpn_certs ~= nil then
    -- Certificates served only to a client that chose their protocol
    -- (ACME's acme-tls/1, RFC 8737), by exact name; the protocol joins
    -- the ALPN list.
    if type(opts.alpn_certs) ~= "table" then
      bad(func, "alpn_certs: a table of protocol = {host = {cert, key}} expected", 2)
    end
    local protocols = {}
    for protocol in pairs(opts.alpn_certs) do protocols[#protocols + 1] = protocol end
    table.sort(protocols)
    spec.alpn = spec.alpn or { "http/1.1" }
    for _, protocol in ipairs(protocols) do
      local entries = opts.alpn_certs[protocol]
      if type(protocol) ~= "string" or #protocol == 0 or #protocol > 255 or type(entries) ~= "table" then
        bad(func, "alpn_certs: a table of protocol = {host = {cert, key}} expected", 2)
      end
      local listed = false
      for _, p in ipairs(spec.alpn) do listed = listed or p == protocol end
      if not listed then
        local copy = {}
        for i, p in ipairs(spec.alpn) do copy[i] = p end
        copy[#copy + 1] = protocol
        spec.alpn = copy
      end
      local names = {}
      for name in pairs(entries) do
        if type(name) ~= "string" or not name:match("^[%w][%w.%-]*$") then
          bad(func, ("alpn_certs[%q]: %q is not a host name"):format(protocol, tostring(name)), 2)
        end
        names[#names + 1] = name
      end
      table.sort(names)
      for _, name in ipairs(names) do
        local entry = entries[name]
        local where = ("alpn_certs[%q][%q]"):format(protocol, name)
        if type(entry) ~= "table" then bad(func, where .. ": a table {cert, key} expected", 2) end
        local id
        id, message, code = identity(entry, name, func, where, protocol)
        if not id then return nil, message, code end
        ids[#ids + 1] = id
      end
    end
  end
  spec.identities = ids
  if opts.client_auth ~= nil then
    local auth = opts.client_auth
    if type(auth) ~= "table" or auth.ca == nil then bad(func, "client_auth: {ca = …, required = true} expected", 2) end
    for key in pairs(auth) do
      if key ~= "ca" and key ~= "required" then bad(func, ("client_auth: unknown key '%s'"):format(tostring(key)), 2) end
    end
    spec.ca, message, code = materials(list_of(auth.ca, "client_auth.ca", func), "client_auth.ca", func)
    if not spec.ca then return nil, message, code end
    spec.client_auth = auth.required == false and "optional" or "required"
  end
  local config
  config, message, code = core.config(spec)
  if not config then return nil, renamed(message, func), code end
  return (setmetatable({ core = config, timeout = timeout }, ServerConfig))
end

---The options of [`server_config`].
---@class std.tls.server_config_options
---@field cert? string the certificate chain, as a path or PEM text; default nil: none
---@field key? string the private key of `cert`, as a path or PEM text; default nil: none
---@field password? string the password of the key or keys; default nil: none
---@field certs? table<string, {cert: string, key: string, password?: string}> certificates by host name, exact or `*.` wildcards, for SNI; default nil: none
---@field alpn_certs? table<string, table<string, {cert: string, key: string, password?: string}>> certificates by protocol, then by host name, served only to clients that choose the protocol; default nil: none
---@field client_auth? {ca: string|string[], required?: boolean} the CA roots that client certificates chain to; `required` (default true) makes a certificate mandatory; default nil: no client certificates
---@field alpn? string[] protocols to offer, in order; default nil: none
---@field versions? {min?: "1.2"|"1.3", max?: "1.2"|"1.3"} the lowest and highest TLS version; default min "1.2", max "1.3"
---@field tickets? boolean whether session tickets are sent; default nil: on, or off with `client_auth`
---@field timeout? number seconds each handshake may take; default 10

--- Returns a server configuration, made once for [`wrap`] to share.
---
--- The certificates and keys are read and checked here, once, so each
--- connection that is wrapped later reads no file. The options are those of
--- [`listen`] without the address.
---
--- # Examples
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local key = crypto.ecdsa.keypair("P-256")
--- # local cert = assert(tls.certificate({key = key, names = {"localhost"}}))
--- local config = assert(tls.server_config({cert = cert, key = key:pem()}))
--- type(config) --> "table"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: a certificate or a key is neither PEM text nor a file that exists.
--- - `invalid`: the key does not match the certificate.
---
--- ```lua
--- local config, message, code = tls.server_config({cert = "missing.pem", key = "missing.key"})
--- code --> "not_found"
--- ```
---@param opts std.tls.server_config_options the certificates, keys and protocols of the server
---@return std.tls.server_config|nil config the configuration, for [`wrap`]
---@return string? message why it failed
---@return string? code `not_found` or `invalid`, see Errors
function tls.server_config(opts)
  return server_config(check_options(opts, SERVER, "server_config"), "server_config")
end

-- Connections --------------------------------------------------------------------

-- What a TLS connection's buffer reads from and writes to: the core's
-- steps over the socket of a net connection.
local Transport = {}
Transport.__index = Transport

-- The core's messages start with "read: " or "write: ": net adds the
-- call's name ("tls.read_line: ...").
local function unprefixed(value, message, code)
  if value == nil and message then message = message:gsub("^%w+: ", "") end
  return value, message, code
end

function Transport:recv(n) return unprefixed(self.tls:recv(n)) end

function Transport:send(data, from) return unprefixed(self.tls:send(data, from)) end

function Transport:fd() return self.sock:fd() end

function Transport:address(which) return self.sock:address(which) end

function Transport:set(name, value) return self.sock:set(name, value) end

function Transport:shutdown(how) return self.sock:shutdown(how) end

-- What arrived and nobody read (a TLS 1.3 server's session tickets) is
-- read first, without waiting, a few records at most: closing a socket with
-- unread bytes sends a reset, which can discard data the peer has not read
-- yet. Then one try at close_notify (never a wait: closing does not block),
-- and the context and the socket go.
function Transport:close()
  if self.established then
    for _ = 1, 8 do
      local data = self.tls:recv(16384)
      if type(data) ~= "string" or data == "" then break end
    end
    self.tls:close_notify()
  end
  self.tls:free()
  self.sock:close()
end

--- A TLS connection: every method of a [`@std.net`] connection (reads,
--- writes, timeouts, addresses), and what the handshake agreed.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443))
--- conn:version() --> "TLSv1.3"
--- conn:close()
--- ```
---@class std.tls.conn: std.net.conn
---@field package tls_hostname string?
---@field package tls_trust string?
---@field package tls_server boolean?
local Conn = {}
local methods
local SESSION = "luna-tls-session/1\n"

-- The methods of a net connection, with the ones below over them.
local function conn_methods()
  if not methods then
    methods = {}
    for name, func in pairs(internal.Conn) do methods[name] = func end
    for name, func in pairs(Conn) do methods[name] = func end
    methods.__index = methods
  end
  return methods
end

-- The core's connection under a TLS connection, or nil once it is closed.
local function core_of(self)
  ---@diagnostic disable-next-line: invisible, undefined-field
  if not self.closed then return self.sock.tls end
end

local function info(self)
  local c = core_of(self)
  return c and c:info() or {}
end

--- Returns the protocol that ALPN agreed on, or `nil`.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443, {alpn = {"h2", "http/1.1"}}))
--- conn:alpn() --> "h2"
--- ```
---@return string? protocol the agreed protocol, or `nil` when none was agreed
function Conn:alpn() return info(self).alpn end

--- Returns the TLS version that the handshake agreed on.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443))
--- conn:version() --> "TLSv1.3"
--- ```
---@return string version `"TLSv1.2"` or `"TLSv1.3"`
function Conn:version() return info(self).version end

--- Returns the cipher suite, as Mbed TLS names it.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443))
--- conn:cipher() --> "TLS1-3-AES-128-GCM-SHA256"
--- ```
---@return string cipher the cipher suite, such as `TLS1-3-AES-128-GCM-SHA256`
function Conn:cipher() return info(self).cipher end

--- Returns the name the connection is for, or `nil`.
---
--- A client gets the name it verified. A server gets the name the client asked
--- for in SNI, or `nil` when the client asked for none.
---
--- # Examples
---
--- ```lua no-run
--- # local server ---@type std.tls.server
--- local conn = assert(server:accept())
--- conn:hostname() --> "example.com"
--- ```
---@return string? hostname the verified name, or the name the client asked for
function Conn:hostname()
  if self.tls_hostname then return self.tls_hostname end
  return info(self).hostname
end

--- Returns the peer's certificate, or `nil` when there is none to show.
---
--- The table holds `subject`, `issuer`, `sans` (DNS names and addresses),
--- `not_before` and `not_after` (ISO 8601, UTC), `sha256` (hex, of the DER),
--- `pin` (for the `pin` option), `der` and `verified`. It is `nil` when the
--- peer sent no certificate, after a TLS 1.3 resumption (the session keeps
--- none), and on a server for a client certificate that failed verification.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443))
--- local cert = assert(conn:peer_certificate())
--- local verified = cert.verified --> true
--- ```
---@return {subject: string, issuer: string, sans: string[], not_before: string, not_after: string, sha256: string, pin: string, der: string, verified: boolean}? cert the peer's certificate
function Conn:peer_certificate()
  local c = core_of(self)
  local cert = c and c:peer_certificate()
  if not cert or (self.tls_server and not cert.verified) then return nil end
  cert.sha256 = hex(cert.sha256)
  cert.pin = "sha256/" .. crypto_core.base64_encode(cert.spki_sha256)
  cert.spki_sha256 = nil
  return cert
end

--- Returns the session that a client resumes next time, or `nil`.
---
--- It is `nil` until the server sends a session, and on an `insecure`
--- connection. The string holds the session's secrets: whoever has it can read
--- and forge that session's traffic, so keep it like a password. A session
--- resumes only for the same host, with the same `ca`, client certificate and
--- pins.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443))
--- local saved = conn:session()
--- conn:close()
--- local again = assert(tls.connect("example.com", 443, {session = saved}))
--- ```
---@return string? session the session to pass as `{session = session}`
function Conn:session()
  local c = core_of(self)
  if not c or not self.tls_hostname or not self.tls_trust then return nil end
  local saved = c:session()
  return saved and SESSION .. self.tls_hostname .. "\n" .. self.tls_trust .. "\n" .. saved
end

-- Sends close_notify, waiting for the socket up to `deadline`.
local function notify(self, deadline, func)
  while true do
    local c = core_of(self)
    if not c then return nil, ("tls.%s: the socket is closed"):format(func), "closed" end
    local ok, mode, code = c:close_notify()
    if ok then return true end
    if ok == nil then return nil, renamed(mode, func), code end
    local ready, message
    ready, message, code = internal.wait(self, mode, deadline, func)
    if not ready then return nil, message, code end
  end
end

--- Half-closes the connection: `"write"` and `"both"` send close_notify first.
---
--- The peer then reads the end of the data, and the socket shuts down. A
--- client that writes and leaves should call this, then read to the end and
--- close: closing at once can reset the connection before the server has read
--- everything.
---
--- # Examples
---
--- ```lua no-run
--- # local request ---@type string
--- local conn = assert(tls.connect("example.com", 443))
--- assert(conn:write(request))
--- assert(conn:shutdown("write"))
--- local rest = conn:read_all()
--- conn:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `closed`: the connection is already closed.
--- - Any other code: the close_notify or the socket's shutdown failed, with the
---   code [`@std.net`] gives for it.
---@param how "read"|"write"|"both" the half to close
---@return true|nil done `true` when the shutdown is done
---@return string? message why it failed
---@return string? code a stable code, see [`@std.net`]
function Conn:shutdown(how)
  if not core_of(self) then return nil, "tls.shutdown: the socket is closed", "closed" end
  if how == "write" or how == "both" then
    -- After the writes under way (Conn:write's turn): records sent after
    -- close_notify would be dropped by the peer.
    local async = package.loaded["@std.async"]
    ---@private
    if async and not self.write_lock then self.write_lock = async.mutex() end
    local lock = async and self.write_lock
    if lock then lock:lock() end
    local r = { pcall(notify, self, nil, "shutdown") }
    if lock then lock:unlock() end
    if not r[1] then error(r[2], 0) end
    if not r[2] then return nil, r[3], r[4] end
  end
  return internal.Conn.shutdown(self, how)
end

-- The handshake, waiting through @std.net up to `deadline`.
local function handshake(conn, deadline, func)
  while true do
    local ok, mode, code = core_of(conn):handshake()
    if ok then
      ---@diagnostic disable-next-line: invisible, undefined-field
      conn.sock.established = true
      return true
    end
    if ok == nil then return nil, renamed(mode, func), code end
    local ready, message
    ready, message, code = internal.wait(conn, mode, deadline, func)
    if not ready then return nil, message, code end
  end
end

-- The raw address of a host given as an address (never sent as SNI).
local function raw_address(host)
  local ip = net.ip(host)
  return ip and ip.raw
end

local function check_hostname(name, func)
  if type(name) ~= "string" or #name == 0 or #name > 253 or name:find("[%c%s]") then
    bad(func, "hostname: a host name expected", 3)
  end
  return (name:gsub("%.$", ""))
end

-- The session to resume for `hostname` under `trust`: only one this module
-- saved for the same name and the same trust.
local function session_for(session, hostname, trust, func)
  if session == nil then return nil end
  if type(session) ~= "string" then bad(func, "session: a string from conn:session() expected", 3) end
  if not trust then return nil end
  local prefix = SESSION .. hostname .. "\n" .. trust .. "\n"
  if session:sub(1, #prefix) ~= prefix then return nil end
  return session:sub(#prefix + 1)
end

-- Makes `raw` (a socket taken from a net connection) a TLS connection and
-- runs the handshake: client with `opts` and `config`, or server with a
-- server configuration. Closes the socket on failure.
---@return std.tls.conn|nil conn, string? message, string? code
local function secure(sock, kind, config, opts, deadline, func)
  local hostname, ip, session
  if opts then
    if not opts.insecure or opts.hostname then
      hostname = check_hostname(opts.hostname, func)
      ip = raw_address(hostname)
    end
    session = hostname and session_for(opts.session, hostname, opts.trust, func)
  end
  local tls_conn, message, code = config:conn(sock:fd(), ip == nil and hostname or nil, ip, session)
  if not tls_conn then
    sock:close()
    return nil, renamed(message, func), code
  end
  local transport = setmetatable({ tls = tls_conn, sock = sock }, Transport)
  local conn = setmetatable(internal.conn(transport, kind, "tls"), conn_methods())
  conn.tls_hostname = hostname
  conn.tls_trust = opts and opts.trust
  conn.tls_server = opts == nil
  local ok
  local done, err = pcall(function() ok, message, code = handshake(conn, deadline, func) end)
  if not done or not ok then conn:close() end
  if not done then error(err, 0) end -- a cancellation: the socket is closed
  if not ok then return nil, message, code end
  if opts and opts.pins then
    local cert = (conn --[[@as std.tls.conn]]):peer_certificate()
    -- A TLS 1.3 resumption shows no certificate: the session was made
    -- under these same pins (the trust it is bound to), so it passed them.
    local matched = cert == nil and session ~= nil
    for _, pin in ipairs(opts.pins) do
      if cert and cert.pin == pin then matched = true end
    end
    if not matched then
      conn:close()
      return nil, ("tls.%s: the server's key matches no pin"):format(func), "certificate"
    end
  end
  return conn --[[@as std.tls.conn]]
end

---The options of [`wrap`] for a client.
---@class std.tls.wrap_options
---@field hostname string the name to verify against the certificate
---@field ca? string|string[] CA certificates to trust, as paths or PEM text; default nil: the system's roots
---@field cert? string the client certificate, as a path or PEM text, for a server that asks for one; default nil: none
---@field key? string the private key of `cert`, as a path or PEM text; default nil: none
---@field password? string the password of `key`; default nil: none
---@field pin? string|string[] `"sha256/"` pins of the server's public key, base64 of its SHA-256; default nil: no pin
---@field alpn? string[] protocols to offer, in order; default nil: none
---@field versions? {min?: "1.2"|"1.3", max?: "1.2"|"1.3"} the lowest and highest TLS version; default min "1.2", max "1.3"
---@field session? string a session from [`Conn:session`] to resume; default nil: a full handshake
---@field timeout? number seconds the handshake may take; default nil: no limit
---@field insecure? boolean skips the certificate and name checks; default false

--- Secures a connection that exists, such as one after STARTTLS or a proxy's
--- CONNECT, and runs its handshake.
---
--- A client passes options, and `hostname` is required. A server passes a
--- configuration from [`server_config`]. The handshake is done when this
--- returns. The connection `conn` is then closed for its own methods, and the
--- returned connection takes its place. Bytes that `conn` received and nobody
--- read are refused, because they came before the handshake.
---
--- # Examples
---
--- ```lua no-run
--- # local net = require("@std.net")
--- local raw = assert(net.tcp.connect("mail.example.com", 587))
--- local secure = assert(tls.wrap(raw, {hostname = "mail.example.com"}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `"certificate"` (expired, untrusted, or a name
--- mismatch), `"tls"`, `"timeout"`, or the codes of [`@std.net`].
---@param conn std.net.conn a connection that is open and has read nothing yet
---@param opts std.tls.wrap_options|std.tls.server_config the options of the client, with `hostname` required; or a server configuration
---@return std.tls.conn|nil conn the secured connection
---@return string? message why it failed
---@return string? code `certificate`, `tls`, `timeout` or a net code, see Errors
function tls.wrap(conn, opts)
  local server = getmetatable(opts) == ServerConfig
  local deadline, config, message, code
  if server then
    deadline = internal.now() + (opts.timeout or HANDSHAKE_TIMEOUT)
    config = opts.core
    opts = nil
  else
    local options = {}
    for key, value in pairs(check_options(opts, CLIENT, "wrap")) do options[key] = value end
    if options.hostname == nil and not options.insecure then
      bad("wrap", "hostname: required to verify the server", 1)
    end
    local timeout = check_timeout(options.timeout, "wrap")
    deadline = timeout and internal.now() + timeout
    options.pins = check_pins(options.pin, "wrap")
    config, message, code = client_config(options, "wrap")
    if not config then return nil, message, code end
    opts = options
  end
  local sock, kind
  sock, kind, code = internal.take(conn, "tls.wrap")
  if not sock then return nil, kind, code end
  return secure(sock, kind, config, opts, deadline, "wrap")
end

---The options of [`connect`].
---@class std.tls.connect_options
---@field hostname? string the name to verify; default nil: the `host` given to [`connect`]
---@field ca? string|string[] CA certificates to trust, as paths or PEM text; default nil: the system's roots
---@field cert? string the client certificate, as a path or PEM text, for a server that asks for one; default nil: none
---@field key? string the private key of `cert`, as a path or PEM text; default nil: none
---@field password? string the password of `key`; default nil: none
---@field pin? string|string[] `"sha256/"` pins of the server's public key, base64 of its SHA-256; default nil: no pin
---@field alpn? string[] protocols to offer, in order; default nil: none
---@field versions? {min?: "1.2"|"1.3", max?: "1.2"|"1.3"} the lowest and highest TLS version; default min "1.2", max "1.3"
---@field session? string a session from [`Conn:session`] to resume; default nil: a full handshake
---@field timeout? number seconds for the connection and the handshake together; default nil: no limit
---@field insecure? boolean skips the certificate and name checks; default false

--- Connects to a host and runs the TLS handshake, verifying the certificate.
---
--- The certificate is verified against the system's roots and against `host`,
--- or against `opts.hostname` when it is given. `opts.timeout` bounds the
--- connection and the handshake together.
---
--- # Examples
---
--- ```lua no-run
--- local conn = assert(tls.connect("example.com", 443, {alpn = {"http/1.1"}}))
--- assert(conn:write("GET / HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n"))
--- print(conn:read_line())
--- conn:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `certificate`: the certificate is expired, untrusted, or names another host.
--- - `tls`: the handshake failed for another reason.
--- - `timeout`: `opts.timeout` ran out.
--- - Any code of [`@std.net`], such as `refused` or `not_found`.
---
--- ```lua no-run
--- local conn, message, code = tls.connect("127.0.0.1", 1, {timeout = 1})
--- local kind = code --> "refused"
--- ```
---@param host string the host name or address to connect to
---@param port integer the port number
---@param opts? std.tls.connect_options the options; `hostname` is the name to verify, `insecure` skips every check
---@return std.tls.conn|nil conn the connection, its handshake done
---@return string? message why it failed
---@return string? code a stable code, see Errors
function tls.connect(host, port, opts)
  if type(host) ~= "string" then bad("connect", "host: a string expected, got " .. type(host), 1) end
  opts = check_options(opts, CLIENT, "connect")
  local timeout = check_timeout(opts.timeout, "connect")
  local deadline = timeout and internal.now() + timeout
  local options = {}
  for key, value in pairs(opts) do options[key] = value end
  options.hostname = options.hostname or host
  options.pins = check_pins(opts.pin, "connect")
  local config, message, code = client_config(options, "connect")
  if not config then return nil, message, code end
  local raw
  raw, message, code = net.tcp.connect(host, port, { timeout = timeout })
  if not raw then return nil, (message:gsub("^net%.tcp%.connect", "tls.connect")), code end
  local sock, kind = internal.take(raw, "tls.connect")
  return secure(sock, kind, config, options, deadline, "connect")
end

--- A TLS server: `accept` gives connections whose handshake is done.
---
--- # Examples
---
--- ```lua no-run
--- local server = assert(tls.listen("*", 8443, {cert = "cert.pem", key = "key.pem"}))
--- local conn = assert(server:accept())
--- conn:close()
--- server:close()
--- ```
---@class std.tls.server
---@field package net std.net.server
---@field package config std.tls.server_config
---@field package closed boolean?
---@field package results std.async.Channel?
---@field package places std.async.Semaphore?
---@field package handshakes table<std.async.Task, true>?
---@field package accepter std.async.Task?
---@field package waiting integer?
local Server = {}
Server.__index = Server

-- Handshakes a server runs at once (with @std.async); the next clients wait
-- in the listen backlog.
local MAX_HANDSHAKES = 64

-- The handshake of a client `raw` connection: the connection, or nil,
-- message, code. A client's failure is never "closed", the server's own
-- code: the loop that stops on "closed" goes on after a client that left.
---@return std.tls.conn|nil conn, string? message, string? code
local function handshake_client(self, raw)
  local sock, kind = internal.take(raw, "tls.accept")
  local timeout = self.config.timeout or HANDSHAKE_TIMEOUT
  local conn, message, code = secure(sock, kind, self.config.core, nil, internal.now() + timeout, "accept")
  if conn then return conn end
  if code == "closed" then code = "reset" end
  return nil, message, code
end

-- With @std.async, one task per server accepts clients and runs each
-- handshake in a task of its own while `accept` waits for the first that
-- ends: a client that stays silent holds one place, not the server. A
-- place (MAX_HANDSHAKES in all) is held from the TCP accept until a caller
-- takes the handshake's result, so results never outnumber the channel's
-- room. The tasks are detached (a timeout around one `accept` call does not
-- stop the handshakes the next call will take); the accepting task runs
-- while some caller waits, and `close` stops everything.
local function start_accepter(self, async)
  if self.accepter and not self.accepter:done() then return end
  local results, places, handshakes = self.results, self.places, self.handshakes
  self.accepter = async.spawn({ name = "tls accept", detached = true }, function()
    while true do
      places:acquire()
      local ok, raw, message, code = pcall(self.net.accept, self.net)
      if not ok or not raw then
        places:release()
        if not ok then error(raw, 0) end
        results:try_send({ false, (message:gsub("^net%.", "tls.")), code })
        return
      end
      local task
      task = async.spawn({ name = "tls handshake", detached = true }, function()
        local r = { pcall(handshake_client, self, raw) }
        handshakes[task] = nil
        if not r[1] then
          places:release()
          error(r[2], 0) -- cancelled by close: the socket is closed
        end
        if not results:try_send({ r[2] or false, r[3], r[4], place = true }) then
          places:release()
          if r[2] then r[2]:close() end
        end
      end)
      handshakes[task] = true
    end
  end)
end

-- A result taken from the channel: its place is free again. The channel
-- is closed (nil) once the server is.
local function taken(self, item)
  if not item then return nil, "tls.accept: the socket is closed", "closed" end
  if item.place then self.places:release() end
  return item[1] or nil, item[2], item[3]
end

local function accept_async(self, async, opts)
  if not self.results then
    self.results = async.channel(MAX_HANDSHAKES + 1)
    self.places = async.semaphore(MAX_HANDSHAKES)
    self.handshakes = {}
    self.waiting = 0
  end
  local item = self.results:try_receive()
  if item then return taken(self, item) end
  if self.closed then return nil, "tls.accept: the socket is closed", "closed" end
  start_accepter(self, async)
  local cases = { { self.results, "receive" } }
  if opts.timeout then cases[2] = { timeout = opts.timeout } end
  self.waiting = self.waiting + 1
  local ok, index
  ok, index, item = pcall(async.select, cases)
  self.waiting = self.waiting - 1
  if self.waiting == 0 and self.accepter then
    -- It unwinds before a later accepter runs (tasks run in order).
    self.accepter:cancel()
    self.accepter = nil
  end
  if not ok then error(index, 0) end
  if index == 2 then return nil, "tls.accept: timeout", "timeout" end
  return taken(self, item)
end

---The options of [`accept`].
---@class std.tls.accept_options
---@field timeout? number seconds to wait for a client; default nil: no limit

--- Waits for the next client whose TLS handshake is done, and returns it.
---
--- With [`@std.async`] loaded, handshakes run at once (64 at most), so a
--- client that stays silent holds one of them, not the server. Without it,
--- handshakes go one at a time, so use [`@std.async`] to serve many clients.
--- Each handshake has the server's `timeout`, 10 seconds by default.
---
--- # Examples
---
--- ```lua no-run
--- # local server ---@type std.tls.server
--- while true do
---   local conn, message, code = server:accept()
---   if conn then conn:close() elseif code == "closed" then break end
--- end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when one client's handshake fails: `"certificate"`,
--- `"tls"`, `"timeout"` or `"reset"`. The server goes on, so call `accept` again.
--- `"closed"` means the server is closed, and it is the reason to stop.
---@param opts? std.tls.accept_options the seconds to wait for a client; no limit when nil
---@return std.tls.conn|nil conn the client's connection, its handshake done
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Server:accept(opts)
  if opts ~= nil and type(opts) ~= "table" then bad("accept", "options: a table expected", 1) end
  opts = opts or {}
  check_timeout(opts.timeout, "accept")
  local async = package.loaded["@std.async"]
  if async then
    return accept_async(self, async, opts)
  end
  local raw, message, code = self.net:accept(opts --[[@as {timeout?: number}]])
  if not raw then return nil, (message:gsub("^net%.", "tls.")), code end
  return handshake_client(self, raw)
end

--- Returns the address that the server is bound to.
---
--- # Examples
---
--- ```lua no-run
--- # local server ---@type std.tls.server
--- local host, port = server:address()
--- local bound = port --> 8443
--- ```
---@return string|nil host the host the server listens on, or `nil` when the address cannot be read
---@return integer|string? port the port number, or a message when `host` is `nil`
function Server:address() return self.net:address() end

--- Stops the server: it stops listening, and the handshakes under way stop.
---
--- A task that waits in `server:accept` gets `"closed"`. The clients whose
--- handshakes had finished are closed.
---
--- # Examples
---
--- ```lua no-run
--- # local server ---@type std.tls.server
--- server:close()
--- ```
function Server:close()
  if self.closed then return end
  self.closed = true
  self.net:close()
  if self.accepter then self.accepter:cancel() end
  for task in pairs(self.handshakes or {}) do task:cancel() end
  while self.results do
    local item = self.results:try_receive()
    if not item then break end
    if item.place then self.places:release() end
    if item[1] then item[1]:close() end
  end
  if self.results then self.results:close() end -- wakes the callers waiting in accept
end

--- Returns the descriptor of the listening socket.
---
--- It is the number [`@std.net`] uses for the listener, for example to wait
--- for it. Close the server with `server:close()`, not with this descriptor.
---
--- # Examples
---
--- ```lua no-run
--- # local server ---@type std.tls.server
--- local kind = type(server:fd()) --> "number"
--- ```
---@return integer fd the descriptor
function Server:fd() return self.net:fd() end

--- Replaces the server's certificates and settings, without a restart.
---
--- The handshakes that start afterwards use the new ones. The connections that
--- were already made keep theirs, so renewed certificates can go in this way.
---
--- # Examples
---
--- ```lua no-run
--- # local server ---@type std.tls.server
--- assert(server:configure({cert = "new.pem", key = "new.key"} --[[@as table]]))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` for a certificate or a key that is not found or
--- not valid, as [`server_config`] gives them. The settings stay as they were.
---@param opts table|std.tls.server_config the options of [`listen`] without the network ones, or a configuration from [`server_config`]
---@return true|nil ok `true` when the new settings are in use
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Server:configure(opts)
  if getmetatable(opts) == ServerConfig then
    self.config = opts
    return true
  end
  if type(opts) ~= "table" then bad("server:configure", "options or a tls.server_config expected", 1) end
  check_options(opts, SERVER, "server:configure")
  local config, message, code = server_config(opts, "server:configure")
  if not config then return nil, message, code end
  self.config = config
  return true
end

---The options of [`listen`].
---@class std.tls.listen_options
---@field cert? string the certificate chain, as a path or PEM text; default nil: none
---@field key? string the private key of `cert`, as a path or PEM text; default nil: none
---@field password? string the password of the key or keys; default nil: none
---@field certs? table<string, {cert: string, key: string, password?: string}> certificates by host name, exact or `*.` wildcards, for SNI; default nil: none
---@field client_auth? {ca: string|string[], required?: boolean} the CA roots that client certificates chain to; `required` (default true) makes a certificate mandatory; default nil: no client certificates
---@field alpn? string[] protocols to offer, in order; default nil: none
---@field versions? {min?: "1.2"|"1.3", max?: "1.2"|"1.3"} the lowest and highest TLS version; default min "1.2", max "1.3"
---@field tickets? boolean whether session tickets are sent; default nil: on, or off with `client_auth`
---@field timeout? number seconds each handshake may take; default 10
---@field backlog? integer pending connections allowed; default nil: 128
---@field reuse_port? boolean lets several sockets bind the port; default nil: false
---@field v6_only? boolean accepts IPv6 clients only, on an IPv6 address; default nil: false
---@field alpn_certs? table<string, table<string, {cert: string, key: string, password?: string}>> certificates by protocol, then by host name, served only to clients that choose the protocol; default nil: none

--- Listens on a host and a port as a TLS server.
---
--- The server needs a certificate: `cert` and `key`, or `certs` by host name.
--- Host names are exact, or `*.` wildcards, for SNI. `cert` and `key` serve
--- the clients that ask for no name, or for another one. The network options
--- (`backlog`, `reuse_port`, `v6_only`) are those of [`@std.net`].
---
--- # Examples
---
--- ```lua no-run
--- local server = assert(tls.listen("*", 8443, {cert = "cert.pem", key = "key.pem"}))
--- local conn = assert(server:accept())
--- assert(conn:write("hello\n"))
--- conn:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: a certificate or a key that is not found or
--- not valid (as [`server_config`] gives them), or a network code, see
--- [`@std.net`].
---@param host string the address to listen on, or `*` for every address
---@param port integer the port number
---@param opts std.tls.listen_options the certificates, the protocols and the network options
---@return std.tls.server|nil server the listening server
---@return string? message why it failed
---@return string? code a stable code, see Errors
function tls.listen(host, port, opts)
  if type(opts) ~= "table" then bad("listen", "options: a table with cert and key expected", 1) end
  local tls_opts, net_opts = {}, {}
  for key, value in pairs(opts) do
    if LISTEN[key] then net_opts[key] = value else tls_opts[key] = value end
  end
  check_options(tls_opts, SERVER, "listen")
  local config, message, code = server_config(tls_opts, "listen")
  if not config then return nil, message, code end
  local server
  server, message, code = net.tcp.listen(host, port, net_opts)
  if not server then return nil, (message:gsub("^net%.tcp%.listen", "tls.listen")), code end
  return (setmetatable({ net = server, config = config }, Server))
end

--- Returns a TLS server over a net server that is already listening.
---
--- The listener can be one that the process inherited, such as a socket
--- passed by a supervisor. The options are those of [`listen`] except
--- `backlog`, `reuse_port` and `v6_only`, which the listener already has.
---
--- # Examples
---
--- ```lua no-run
--- # local net = require("@std.net")
--- local listener = assert(net.tcp.from_fd(3))
--- local server = assert(tls.server(listener, {cert = "cert.pem", key = "key.pem"}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` for a certificate or a key that is not found or
--- not valid, as [`server_config`] gives them.
---@param listener std.net.server a server that is listening already
---@param opts table the options of [`listen`], without the network ones
---@return std.tls.server|nil server the server over the listener
---@return string? message why it failed
---@return string? code a stable code, see Errors
function tls.server(listener, opts)
  if type(listener) ~= "table" or type(listener.accept) ~= "function" then
    bad("server", "a @std.net server expected", 2)
  end
  if type(opts) ~= "table" then bad("server", "options: a table with cert and key expected", 2) end
  check_options(opts, SERVER, "server")
  local config, message, code = server_config(opts, "server")
  if not config then return nil, message, code end
  return (setmetatable({ net = listener, config = config }, Server))
end

-- Certificates and signing requests ------------------------------------------------

-- A private key as PEM: text, a file, or a @std.crypto key.
local function key_pem(key, func)
  if type(key) == "table" and type(key.pem) == "function" then return key:pem() end
  if type(key) ~= "string" then bad(func, "key: PEM text, a path or a @std.crypto key expected", 3) end
  return material(key, "key", func)
end

local function check_names(names, func, required)
  if names == nil and not required then return {} end
  if type(names) ~= "table" or (required and #names == 0) or #names > 100 then
    bad(func, "names: a list of 1 to 100 host names or addresses expected", 3)
  end
  for _, name in ipairs(names) do
    if type(name) ~= "string" or #name == 0 or #name > 253 or not name:match("^[%w*:.%-]+$") then
      bad(func, ("names: %q is not a host name or an address"):format(tostring(name)), 3)
    end
  end
  return names
end

local function check_subject(subject, names, func)
  if subject == nil then
    local first = names[1]
    return first and "CN=" .. first or "CN=luna"
  end
  if type(subject) ~= "string" or not subject:find("=", 1, true) then
    bad(func, 'subject: a distinguished name expected ("CN=example.com,O=Example")', 3)
  end
  return subject
end

local CSR = set("key", "names", "subject")

---The options of [`csr`].
---@class std.tls.csr_options
---@field key string|table the private key: PEM text, a path, or a `@std.crypto` key
---@field names string[] the host names and addresses, 1 to 100
---@field subject? string the distinguished name, such as `CN=example.com,O=Example`; default `CN=` and the first name

--- Returns a certificate signing request (PEM) for host names, signed by a key.
---
--- The request asks for `names` (host names and addresses), in the form that
--- ACME and other certificate authorities take. Its subject is `CN=` and the
--- first name, unless `subject` is given.
---
--- # Examples
---
--- ```lua
--- local crypto = require("@std.crypto")
--- local key = crypto.ecdsa.keypair("P-256")
--- local csr = assert(tls.csr({key = key, names = {"example.com", "www.example.com"}}))
--- tls.csr_info(csr).names[2] --> "www.example.com"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `key` is neither PEM text nor a file that exists.
--- - `invalid`: `key` is PEM text, or a file, that is not a private key.
---
--- # Raises
---
--- Raises if `names` is not a list of 1 to 100 host names or addresses.
---@param opts std.tls.csr_options the key (PEM text, a path or a `@std.crypto` key), the names, and an optional subject such as `CN=example.com,O=Example`
---@return string|nil pem the request, in PEM
---@return string? message why it failed
---@return string? code a stable code, see Errors
function tls.csr(opts)
  check_options(opts, CSR, "csr")
  local names = check_names(opts.names, "csr", true)
  local key, message, code = key_pem(opts.key, "csr")
  if not key then return nil, message, code end
  return core.csr({ key = key, names = names, subject = check_subject(opts.subject, names, "csr") })
end

--- Returns the names and the subject that a certificate signing request asks for.
---
--- The request's signature is checked first. The subject is in the form
--- `CN=example.com`.
---
--- # Examples
---
--- ```lua
--- # local key = require("@std.crypto").ecdsa.keypair("P-256")
--- # local csr = assert(tls.csr({key = key, names = {"example.com"}}))
--- local info = assert(tls.csr_info(csr))
--- info.names[1] --> "example.com"
--- info.subject --> "CN=example.com"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `invalid` when `pem` is not a certificate
--- signing request, or its signature does not check.
---@param pem string the request, in PEM
---@return {names: string[], subject: string?}|nil info the names and the subject
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function tls.csr_info(pem)
  if type(pem) ~= "string" then bad("csr_info", "a PEM or DER request expected", 1) end
  return core.csr_info(pem)
end

--- Returns the fields of a certificate, read from PEM text or from DER.
---
--- The fields are those of `conn:peer_certificate()`: `subject`, `issuer`,
--- `sans`, `not_before`, `not_after`, `sha256`, `pin` and `der`. There are also
--- `serial` (hex), `aki` (the authority key identifier, when it has one) and
--- `acme_identifier` (the digest of ACME's TLS-ALPN-01 challenge, when it has one).
---
--- # Examples
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local key = crypto.ecdsa.keypair("P-256")
--- # local pem = assert(tls.certificate({key = key, names = {"example.com"}, days = 30}))
--- local info = assert(tls.certificate_info(pem))
--- info.sans[1] --> "example.com"
--- info.subject --> "CN=example.com"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `invalid` when the input is not a certificate.
---@param pem string the certificate, as PEM text or DER
---@return {subject: string, issuer: string, sans: string[], not_before: string, not_after: string, sha256: string, pin: string, der: string, serial: string, aki: string?, acme_identifier: string?}|nil info the fields of the certificate
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function tls.certificate_info(pem)
  if type(pem) ~= "string" then bad("certificate_info", "a PEM or DER certificate expected", 1) end
  local info, message, code = core.certificate_info(pem)
  if not info then return nil, message, code end
  info.sha256 = hex(info.sha256)
  info.pin = "sha256/" .. crypto_core.base64_encode(info.spki_sha256)
  info.spki_sha256 = nil
  info.serial = hex(info.serial)
  return info
end

local CERTIFICATE = set("key", "csr", "names", "subject", "issuer", "days", "not_before", "not_after", "ca",
  "acme_identifier")

local function utc(seconds) return os.date("!%Y%m%d%H%M%S", math.floor(seconds)) end

---The options of [`certificate`].
---@class std.tls.certificate_options
---@field key? string|table the private key of the certificate, self-signed by it: PEM text, a path, or a `@std.crypto` key; one of `key` and `csr` is required
---@field csr? string a request, in PEM or DER, whose key is signed; needs `issuer`
---@field names? string[] host names and addresses for the certificate; default nil: none
---@field subject? string the distinguished name; default `CN=` and the first name, or `CN=luna`
---@field issuer? {cert: string, key: string|table} the CA that signs the certificate, as PEM text, paths or `@std.crypto` keys; default nil: self-signed
---@field days? number days the certificate stays valid; default 90
---@field not_before? number Unix time the validity starts; default nil: one hour ago
---@field not_after? number Unix time the validity ends; default nil: `not_before` plus `days`
---@field ca? boolean makes a CA certificate; default false
---@field acme_identifier? string the 32 bytes of a SHA-256, for ACME's TLS-ALPN-01 certificate (RFC 8737); default nil: none

--- Returns a certificate in PEM, self-signed by a key or signed by a CA.
---
--- The certificate is valid from `not_before` (an hour ago by default) for
--- `days` (90 by default), or until `not_after`, as Unix times. It is
--- self-signed by `key`, unless `issuer` (a CA's `{cert, key}`) signs it. Keys
--- are ECDSA or RSA. `ca = true` makes a CA certificate, and `acme_identifier`
--- makes ACME's TLS-ALPN-01 certificate (RFC 8737).
---
--- # Examples
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local key = crypto.ecdsa.keypair("P-256")
--- local cert = assert(tls.certificate({key = key, names = {"localhost", "127.0.0.1"}, days = 30}))
--- tls.certificate_info(cert).subject --> "CN=localhost"
--- ```
---
--- With a server that uses it:
---
--- ```lua no-run
--- # local crypto = require("@std.crypto")
--- # local key = crypto.ecdsa.keypair("P-256")
--- # local cert = assert(tls.certificate({key = key, names = {"localhost"}}))
--- local server = assert(tls.listen("127.0.0.1", 8443, {cert = cert, key = key:pem()}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `key` is neither PEM text nor a file that exists.
--- - `invalid`: `key` is PEM text, or a file, that is not a private key.
---@param opts std.tls.certificate_options the key (PEM text, a path or a `@std.crypto` key), or a request (`csr`) whose key is signed; `names` are host names and addresses
---@return string|nil pem the certificate, in PEM
---@return string? message why it failed
---@return string? code `not_found` or `invalid`, see Errors
function tls.certificate(opts)
  local func = "certificate"
  check_options(opts, CERTIFICATE, func)
  if (opts.key == nil) == (opts.csr == nil) then bad(func, "key or csr expected (one of them)", 1) end
  if opts.csr ~= nil and opts.issuer == nil then bad(func, "a certificate for a request needs an issuer", 1) end
  local names = check_names(opts.names, func, false)
  local spec = { names = names, subject = check_subject(opts.subject, names, func), ca = opts.ca == true }
  local message, code
  if opts.key ~= nil then
    spec.key, message, code = key_pem(opts.key, func)
    if not spec.key then return nil, message, code end
  else
    if type(opts.csr) ~= "string" then bad(func, "csr: a PEM or DER request expected", 1) end
    spec.csr = opts.csr
  end
  if opts.issuer ~= nil then
    local issuer = opts.issuer
    if type(issuer) ~= "table" or type(issuer.cert) ~= "string" or issuer.key == nil then
      bad(func, "issuer: {cert, key} expected", 1)
    end
    spec.issuer_cert, message, code = material(issuer.cert, "issuer.cert", func)
    if not spec.issuer_cert then return nil, message, code end
    spec.issuer_key, message, code = key_pem(issuer.key, func)
    if not spec.issuer_key then return nil, message, code end
  end
  for _, field in ipairs({ "days", "not_before", "not_after" }) do
    local v = opts[field]
    if v ~= nil and (type(v) ~= "number" or v ~= v or v < 0) then bad(func, field .. ": a number expected", 1) end
  end
  local now = os.time()
  local from = opts.not_before or now - 3600
  local to = opts.not_after or from + (opts.days or 90) * 86400
  if to <= from then bad(func, "the certificate ends before it starts", 1) end
  spec.not_before, spec.not_after = utc(from), utc(to)
  if opts.acme_identifier ~= nil then
    if type(opts.acme_identifier) ~= "string" or #opts.acme_identifier ~= 32 then
      bad(func, "acme_identifier: the 32 bytes of a SHA-256 expected", 1)
    end
    spec.acme = opts.acme_identifier
  end
  -- A positive serial of 128 random bits (RFC 5280: at most 20 bytes).
  local serial = crypto_core.random(16)
  spec.serial = string.char(serial:byte(1) % 128 + (serial:byte(1) % 128 == 0 and 1 or 0)) .. serial:sub(2)
  return core.certificate(spec)
end

return tls
