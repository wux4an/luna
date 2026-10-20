-- @std.tls: TLS 1.2 and 1.3 clients and servers (docs/specs/std-tls.md).
-- A Lua module over the TLS part of @std.crypto's core (Mbed TLS over the
-- same TF-PSA-Crypto, @std.crypto.native.tls) and @std.net: a TLS
-- connection is a net connection over a TLS transport, so it reads, writes
-- and waits exactly as a TCP one.
local core = require("@std.crypto.native.tls")
local crypto_core = require("@std.crypto.native")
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
    for _, name in ipairs({...}) do t[name] = true end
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

local VERSIONS = {["1.2"] = 1, ["1.3"] = 2}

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
    if type(value) == "string" then return {value} end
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
    if entry.password ~= nil and type(entry.password) ~= "string" then bad(func, where .. ": password: a string expected", 3) end
    local chain, message, code = material(entry.cert, "cert", func)
    if not chain then return nil, message, code end
    local key
    key, message, code = material(entry.key, "key", func)
    if not key then return nil, message, code end
    return {chain = {chain}, key = key, password = entry.password, name = name, alpn = alpn}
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
    local spec = {server = false, insecure = opts.insecure == true, alpn = check_alpn(opts.alpn, func)}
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
        spec.identities = {id}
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
        local parts = {"ca", spec.ca and table.concat(spec.ca, "\0") or "system", "cert",
                       spec.identities and spec.identities[1].chain[1] or "", "pins", table.concat(pins, " ")}
        opts.trust = hex(crypto_core.hash("sha256", table.concat(parts, "\0\0")))
    end
    return config
end

---A server configuration, made once and shared by every connection it
---accepts (`tls.wrap(conn, config)`).
---@class std.tls.server_config
---@field package core userdata
---@field package timeout number?
local ServerConfig = {}
ServerConfig.__index = ServerConfig

---@return std.tls.server_config|nil config, string? message, string? code
local function server_config(opts, func)
    local spec = {server = true, alpn = check_alpn(opts.alpn, func)}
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
        spec.alpn = spec.alpn or {"http/1.1"}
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
    return (setmetatable({core = config, timeout = timeout}, ServerConfig))
end

---A server configuration for `tls.wrap` (the options of `tls.listen`):
---certificates and keys are read and checked once.
---
---```lua
---local config = assert(tls.server_config({cert = "cert.pem", key = "key.pem"}))
---local secure = assert(tls.wrap(raw_conn, config))
---```
---@param opts {cert?: string, key?: string, password?: string, certs?: table<string, {cert: string, key: string, password?: string}>, alpn_certs?: table<string, table<string, {cert: string, key: string, password?: string}>>, client_auth?: {ca: string|string[], required?: boolean}, alpn?: string[], versions?: {min?: "1.2"|"1.3", max?: "1.2"|"1.3"}, tickets?: boolean, timeout?: number}
---@return std.tls.server_config|nil config
---@return string? message
---@return string? code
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

---A TLS connection: every method of a `@std.net` connection (reads,
---writes, timeouts, addresses), and what the handshake agreed.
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

---The protocol ALPN agreed on, or `nil`.
---@return string?
function Conn:alpn() return info(self).alpn end

---`"TLSv1.2"` or `"TLSv1.3"`.
---@return string
function Conn:version() return info(self).version end

---The cipher suite, as Mbed TLS names it (`"TLS1-3-AES-128-GCM-SHA256"`).
---@return string
function Conn:cipher() return info(self).cipher end

---A client's: the name it verified; a server's: the name the client asked
---for (SNI), or `nil`.
---@return string?
function Conn:hostname()
    if self.tls_hostname then return self.tls_hostname end
    return info(self).hostname
end

---The peer's certificate: `subject`, `issuer`, `sans` (DNS names and
---addresses), `not_before`, `not_after` (ISO 8601, UTC), `sha256` (hex, of
---the DER), `pin` (for the `pin` option), `der` and `verified`; `nil` if
---the peer sent none, after a TLS 1.3 resumption (the session keeps no
---certificate), and on a server for a client certificate that failed
---verification (`client_auth = {required = false}`): a certificate a
---server returns is always one its `ca` vouches for.
---@return {subject: string, issuer: string, sans: string[], not_before: string, not_after: string, sha256: string, pin: string, der: string, verified: boolean}?
function Conn:peer_certificate()
    local c = core_of(self)
    local cert = c and c:peer_certificate()
    if not cert or (self.tls_server and not cert.verified) then return nil end
    cert.sha256 = hex(cert.sha256)
    cert.pin = "sha256/" .. crypto_core.base64_encode(cert.spki_sha256)
    cert.spki_sha256 = nil
    return cert
end

---A client's: the session to resume next time (`{session = s}`), or `nil`
---before the server sent one and on an `insecure` connection. It holds the
---session's secrets: whoever has it can read and forge that session's
---traffic, so keep it like a password and never take one from elsewhere.
---It resumes only for the same host with the same `ca`, client
---certificate and pins.
---@return string?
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

---Half-closes: `"write"` and `"both"` send close_notify first (the peer
---reads the end), then shut the socket down. A client that writes and
---leaves ends this way, then reads to the end and closes: closing at once
---can reset the connection before the server has read everything (a TLS
---1.3 server's session ticket that arrives after the close).
---
---```lua
---conn:write(request)
---conn:shutdown("write")
---local rest = conn:read_all()
---conn:close()
---```
---@param how "read"|"write"|"both"
---@return true|nil done
---@return string? message
---@return string? code
function Conn:shutdown(how)
    if not core_of(self) then return nil, "tls.shutdown: the socket is closed", "closed" end
    if how == "write" or how == "both" then
        -- After the writes under way (Conn:write's turn): records sent after
        -- close_notify would be dropped by the peer.
        local async = package.loaded["@std.async"]
        if async and not self.write_lock then self.write_lock = async.mutex() end
        local lock = async and self.write_lock
        if lock then lock:lock() end
        local r = {pcall(notify, self, nil, "shutdown")}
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
    local transport = setmetatable({tls = tls_conn, sock = sock}, Transport)
    local conn = setmetatable(internal.conn(transport, kind, "tls"), conn_methods())
    conn.tls_hostname = hostname
    conn.tls_trust = opts and opts.trust
    conn.tls_server = opts == nil
    local ok
    local done, err = pcall(function() ok, message, code = handshake(conn, deadline, func) end)
    if not done or not ok then conn:close() end
    if not done then error(err, 0) end      -- a cancellation: the socket is closed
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

---Secures a connection that exists (after STARTTLS, a proxy's CONNECT…):
---a client with options (`hostname` is required), a server with a
---configuration from `tls.server_config`. The handshake is done when it
---returns; `conn` is then this connection's, and closed for its own
---methods. Bytes `conn` received and nobody read are refused (they came
---before the handshake).
---
---```lua
---local raw = assert(net.tcp.connect("mail.example.com", 587))
---local secure = assert(tls.wrap(raw, {hostname = "mail.example.com"}))
---```
---@param conn std.net.conn
---@param opts {hostname: string, ca?: string|string[], cert?: string, key?: string, password?: string, pin?: string|string[], alpn?: string[], versions?: {min?: "1.2"|"1.3", max?: "1.2"|"1.3"}, session?: string, timeout?: number, insecure?: boolean}|std.tls.server_config
---@return std.tls.conn|nil conn
---@return string? message
---@return string? code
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

---Connects to `host` on `port` and runs the handshake: the certificate is
---verified against the system's roots and `host` (or `opts.hostname`).
---`opts.timeout` bounds all of it. Fails with `nil, message, code`:
---`"certificate"` (expired, untrusted, name mismatch…), `"tls"`,
---`"timeout"`, or the network's codes (`refused`, `not_found`…).
---
---```lua
---local conn = assert(tls.connect("example.com", 443, {alpn = {"http/1.1"}}))
---conn:write("GET / HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n")
---print(conn:read_line())
---conn:close()
---```
---@param host string
---@param port integer
---@param opts? {hostname?: string, ca?: string|string[], cert?: string, key?: string, password?: string, pin?: string|string[], alpn?: string[], versions?: {min?: "1.2"|"1.3", max?: "1.2"|"1.3"}, session?: string, timeout?: number, insecure?: boolean}
---@return std.tls.conn|nil conn
---@return string? message
---@return string? code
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
    raw, message, code = net.tcp.connect(host, port, {timeout = timeout})
    if not raw then return nil, (message:gsub("^net%.tcp%.connect", "tls.connect")), code end
    local sock, kind = internal.take(raw, "tls.connect")
    return secure(sock, kind, config, options, deadline, "connect")
end

---A TLS server: `accept` gives connections whose handshake is done.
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
    self.accepter = async.spawn({name = "tls accept", detached = true}, function()
        while true do
            places:acquire()
            local ok, raw, message, code = pcall(self.net.accept, self.net)
            if not ok or not raw then
                places:release()
                if not ok then error(raw, 0) end
                results:try_send({false, (message:gsub("^net%.", "tls.")), code})
                return
            end
            local task
            task = async.spawn({name = "tls handshake", detached = true}, function()
                local r = {pcall(handshake_client, self, raw)}
                handshakes[task] = nil
                if not r[1] then
                    places:release()
                    error(r[2], 0)                    -- cancelled by close: the socket is closed
                end
                if not results:try_send({r[2] or false, r[3], r[4], place = true}) then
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
    local cases = {{self.results, "receive"}}
    if opts.timeout then cases[2] = {timeout = opts.timeout} end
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

---The next client whose handshake is done (`opts.timeout` bounds the
---wait). With @std.async, handshakes run at once (64 at most), so a client
---that stays silent holds one of them, not the server; without it they go
---one at a time (to serve many clients, use @std.async). Each handshake has
---the server's `timeout` (10 seconds by default). A client whose
---handshake fails is `nil, message, code` (`"certificate"`, `"tls"`,
---`"timeout"`, `"reset"`…): call `accept` again; `"closed"` only once the
---server is closed.
---
---```lua
---while true do
---    local conn, err, code = server:accept()
---    if conn then handle(conn) elseif code == "closed" then break end
---end
---```
---@param opts? {timeout?: number}
---@return std.tls.conn|nil conn
---@return string? message
---@return string? code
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

---The address bound: host and port (or nil and a message).
---@return string|nil host
---@return integer|string? port
function Server:address() return self.net:address() end

---Stops listening; a task waiting in `accept` gets `"closed"`, the
---handshakes under way stop and the clients they had finished close.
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
    if self.results then self.results:close() end     -- wakes the callers waiting in accept
end

---The descriptor.
---@return integer
function Server:fd() return self.net:fd() end

---Replaces the server's certificates and settings (the options of
---`tls.listen` but `backlog`, `reuse_port` and `v6_only`, or a
---`tls.server_config`): the handshakes that start afterwards use them,
---the connections already made keep theirs. Renewed certificates go in
---this way, without a restart.
---
---```lua
---assert(server:configure({cert = "new.pem", key = "new.key"}))
---```
---@param opts table|std.tls.server_config
---@return true|nil ok
---@return string? message
---@return string? code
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

---Listens on `host` and `port` (as `net.tcp.listen`, with its `backlog`,
---`reuse_port` and `v6_only`) with a certificate: `cert` and `key`, or
---`certs` by host name (exact names and `*.` wildcards, for SNI; `cert`
---and `key` serve the clients that ask for no name or another one). Each
---handshake has `timeout` seconds (10 by default).
---
---```lua
---local server = assert(tls.listen("*", 8443, {cert = "cert.pem", key = "key.pem"}))
---local conn = assert(server:accept())
---conn:write("hello\n")
---conn:close()
---```
---@param host string
---@param port integer
---@param opts {cert?: string, key?: string, password?: string, certs?: table<string, {cert: string, key: string, password?: string}>, client_auth?: {ca: string|string[], required?: boolean}, alpn?: string[], versions?: {min?: "1.2"|"1.3", max?: "1.2"|"1.3"}, tickets?: boolean, timeout?: number, backlog?: integer, reuse_port?: boolean, v6_only?: boolean}
---@return std.tls.server|nil server
---@return string? message
---@return string? code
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
    return (setmetatable({net = server, config = config}, Server))
end

---A TLS server over a @std.net server that is already listening (one a
---process inherited: `net.tcp.from_fd`), with the options of
---`tls.listen` but `backlog`, `reuse_port` and `v6_only`.
---
---```lua
---local server = assert(tls.server(assert(net.tcp.from_fd(3)), {cert = "cert.pem", key = "key.pem"}))
---```
---@param listener std.net.server
---@param opts table
---@return std.tls.server|nil server
---@return string? message
---@return string? code
function tls.server(listener, opts)
    if type(listener) ~= "table" or type(listener.accept) ~= "function" then
        bad("server", "a @std.net server expected", 2)
    end
    if type(opts) ~= "table" then bad("server", "options: a table with cert and key expected", 2) end
    check_options(opts, SERVER, "server")
    local config, message, code = server_config(opts, "server")
    if not config then return nil, message, code end
    return (setmetatable({net = listener, config = config}, Server))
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

---A certificate signing request (PEM) for `names` (host names and
---addresses), signed by `key` (PEM text, a path or a @std.crypto key),
---as ACME and other CAs take them.
---
---```lua
---local crypto = require("@std.crypto")
---local key = crypto.ecdsa.keypair("p256")
---local csr = assert(tls.csr({key = key, names = {"example.com", "www.example.com"}}))
---```
---@param opts {key: string|table, names: string[], subject?: string}
---@return string|nil pem
---@return string? message
---@return string? code
function tls.csr(opts)
    check_options(opts, CSR, "csr")
    local names = check_names(opts.names, "csr", true)
    local key, message, code = key_pem(opts.key, "csr")
    if not key then return nil, message, code end
    return core.csr({key = key, names = names, subject = check_subject(opts.subject, names, "csr")})
end

---What a certificate signing request asks for, once its signature is
---checked: `{names = {...}, subject = "CN=..."}`.
---
---```lua
---local info = assert(tls.csr_info(csr))
---print(info.names[1])
---```
---@param pem string
---@return {names: string[], subject: string?}|nil info
---@return string? message
---@return string? code
function tls.csr_info(pem)
    if type(pem) ~= "string" then bad("csr_info", "a PEM or DER request expected", 1) end
    return core.csr_info(pem)
end

---A certificate's fields (the first of PEM text, or DER): those of
---`conn:peer_certificate()` (`subject`, `issuer`, `sans`, `not_before`,
---`not_after`, `sha256`, `pin`, `der`) and `serial` (hex), `aki` (the
---authority key identifier's raw bytes, if any) and `acme_identifier`
---(ACME's TLS-ALPN-01 digest, if any).
---
---```lua
---local info = assert(tls.certificate_info(assert(fs.read("cert.pem"))))
---print(info.not_after, info.sans[1])
---```
---@param pem string
---@return {subject: string, issuer: string, sans: string[], not_before: string, not_after: string, sha256: string, pin: string, der: string, serial: string, aki: string?, acme_identifier: string?}|nil info
---@return string? message
---@return string? code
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

---A certificate (PEM): self-signed by `key`, or signed by `issuer`
---(`{cert, key}`, a CA) for `key`'s public part or a request's (`csr`).
---It is valid from `not_before` (default: an hour ago) for `days` (90)
---or until `not_after` (Unix times), for `names` (host names and
---addresses); `ca = true` makes a CA; `acme_identifier` (the 32 bytes of
---SHA-256 of a key authorization) makes ACME's TLS-ALPN-01 certificate
---(RFC 8737). Keys are ECDSA or RSA.
---
---```lua
---local crypto = require("@std.crypto")
---local key = crypto.ecdsa.keypair("p256")
---local cert = assert(tls.certificate({key = key, names = {"localhost", "127.0.0.1"}, days = 30}))
---local server = assert(tls.listen("127.0.0.1", 8443, {cert = cert, key = key:pem()}))
---```
---@param opts {key?: string|table, csr?: string, names?: string[], subject?: string, issuer?: {cert: string, key: string|table}, days?: number, not_before?: number, not_after?: number, ca?: boolean, acme_identifier?: string}
---@return string|nil pem
---@return string? message
---@return string? code
function tls.certificate(opts)
    local func = "certificate"
    check_options(opts, CERTIFICATE, func)
    if (opts.key == nil) == (opts.csr == nil) then bad(func, "key or csr expected (one of them)", 1) end
    if opts.csr ~= nil and opts.issuer == nil then bad(func, "a certificate for a request needs an issuer", 1) end
    local names = check_names(opts.names, func, false)
    local spec = {names = names, subject = check_subject(opts.subject, names, func), ca = opts.ca == true}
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
    for _, field in ipairs({"days", "not_before", "not_after"}) do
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
