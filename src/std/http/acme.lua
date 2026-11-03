-- Certificates from an ACME certificate authority (RFC 8555, Let's Encrypt by
-- default), for a server's TLS: obtained and renewed while the server runs.
--
-- [`tls`] gives the `tls` option of [`@std.http.server`]'s `listen`, which keeps
-- the certificate current. [`obtain`] gets one certificate for a script or a
-- test.
--
-- # Examples
--
-- ```lua no-run
-- local acme = require("@std.http.acme")
-- local cert, key = assert(acme.obtain({domains = {"example.com"}, email = "ops@example.com", cache = "certs/"}))
-- ```
--
-- # Topics
--
-- ## For a server
-- - [`tls`]
--
-- ## One certificate
-- - [`obtain`]
--
-- ## Directories
-- - [`LETS_ENCRYPT`]
-- - [`LETS_ENCRYPT_STAGING`]

-- The protocol is @std.http.internal.acme; the specification is
-- internals/specs/std-http.md ("ACME").

local async = require("@std.async")
local crypto = require("@std.crypto")
local fs = require("@std.fs")
local protocol = require("@std.http.internal.acme")
local json = require("@std.json")
local time = require("@std.time")
local tls = require("@std.tls")

---@class std.http.acme
local acme = {}

--- The URL of the ACME API of Let's Encrypt's production directory.
acme.LETS_ENCRYPT = "https://acme-v02.api.letsencrypt.org/directory"
--- The URL of the ACME API of Let's Encrypt's staging directory: for tests, with
--- certificates that browsers do not trust.
acme.LETS_ENCRYPT_STAGING = "https://acme-staging-v02.api.letsencrypt.org/directory"

local function bad(func, message, level)
  error(("bad argument to 'acme.%s' (%s)"):format(func, message), (level or 1) + 2)
end

local OPTIONS = {
  domains = true,
  email = true,
  cache = true,
  directory = true,
  staging = true,
  challenge = true,
  http_port = true,
  ca = true,
  timeout = true,
  log = true,
}

local function check(opts, func)
  if type(opts) ~= "table" then bad(func, "options: a table expected", 2) end
  for key in pairs(opts) do
    if not OPTIONS[key] then bad(func, ("unknown option '%s'"):format(tostring(key)), 2) end
  end
  if type(opts.domains) ~= "table" or #opts.domains == 0 or #opts.domains > 100 then
    bad(func, "domains: a list of 1 to 100 host names expected", 2)
  end
  for _, d in ipairs(opts.domains) do
    if type(d) ~= "string" or not d:match("^[%w*][%w.%-]*%.[%w%-]+$") and d ~= "localhost" then
      bad(func, ("domains: %q is not a host name"):format(tostring(d)), 2)
    end
  end
  local email = opts.email
  if type(email) == "string" then email = { email } end
  if email ~= nil and type(email) ~= "table" then bad(func, "email: an address or a list expected", 2) end
  for _, e in ipairs(email or {}) do
    if type(e) ~= "string" or not e:match("^[^@%s,]+@[^@%s,]+$") then
      bad(func, ("email: %q is not an address"):format(tostring(e)), 2)
    end
  end
  if opts.cache ~= nil and type(opts.cache) ~= "string" then bad(func, "cache: a directory expected", 2) end
  local challenge = opts.challenge or "tls-alpn-01"
  if challenge ~= "tls-alpn-01" and challenge ~= "http-01" then
    bad(func, 'challenge: "tls-alpn-01" or "http-01" expected', 2)
  end
  if opts.http_port ~= nil and (type(opts.http_port) ~= "number" or opts.http_port % 1 ~= 0 or opts.http_port < 0 or
      opts.http_port > 65535) then
    bad(func, "http_port: a port number expected", 2)
  end
  for _, d in ipairs(opts.domains) do
    if d:find("*", 1, true) and challenge ~= "dns-01" then
      bad(func, "domains: a wildcard needs a dns-01 challenge, which this module does not answer", 2)
    end
  end
  if opts.log ~= nil and type(opts.log) ~= "function" then bad(func, "log: a function(level, message) expected", 2) end
  local directory = opts.directory or (opts.staging and acme.LETS_ENCRYPT_STAGING or acme.LETS_ENCRYPT)
  if type(directory) ~= "string" or not directory:match("^https://") then
    bad(func, "directory: an https URL expected", 2)
  end
  return {
    domains = opts.domains,
    email = email,
    cache = opts.cache,
    directory = directory,
    challenge = challenge,
    http_port = opts.http_port or 80,
    ca = opts.ca,
    timeout = opts.timeout or 300,
    log = opts.log or function(level, message)
      if level == "error" then io.stderr:write("acme: ", message, "\n") end
    end,
  }
end

-- The cache --------------------------------------------------------------------------

local function cache_path(cfg, name) return cfg.cache and (cfg.cache .. "/" .. name) or nil end

local function read_cached(cfg, name)
  local path = cache_path(cfg, name)
  return path and fs.read(path) or nil
end

local function write_cached(cfg, name, data)
  if not cfg.cache then return true end
  local ok, message = fs.mkdir(cfg.cache, { parents = true, mode = "700" })
  if not ok and not fs.exists(cfg.cache) then return nil, message end
  return fs.write(cfg.cache .. "/" .. name, data, { mode = "600", atomic = true })
end

-- A file name for a set of domains: the first, made safe.
local function set_name(cfg) return (cfg.domains[1]:gsub("[^%w.%-]", "_")) end

-- The account key, from the cache or new (and cached).
local function account_key(cfg)
  local pem = read_cached(cfg, "account.key")
  if pem then
    local key = crypto.load_key(pem)
    if key then return key end
  end
  local key = crypto.ecdsa.keypair("P-256")
  local ok, message = write_cached(cfg, "account.key", key:pem())
  if not ok then return nil, "acme: the account key could not be cached: " .. tostring(message), "io" end
  return key
end

local function client_for(cfg)
  local key, message, code = account_key(cfg)
  if not key then return nil, message, code end
  local saved = read_cached(cfg, "account.json")
  local account = saved and json.decode(saved)
  local kid = type(account) == "table" and account.directory == cfg.directory and account.kid or nil
  local c = protocol.new(cfg.directory, key, { ca = cfg.ca, kid = kid })
  if not kid then
    local id
    id, message, code = c:account(cfg.email)
    if not id then return nil, message, code end
    write_cached(cfg, "account.json", json.encode({ directory = cfg.directory, kid = id }))
  end
  return c
end

-- Whether `pem` serves every domain and is not expired.
local function usable(cfg, pem)
  local info = pem and tls.certificate_info(pem)
  if not info then return false end
  local names = {}
  for _, n in ipairs(info.sans) do names[n:lower()] = true end
  for _, d in ipairs(cfg.domains) do if not names[d:lower()] then return false end end
  local to = protocol.utc_seconds(info.not_after)
  return to and to > os.time() + 60, info
end

-- When to renew `pem`: the CA's renewal window (a random moment in it), or
-- two thirds into the certificate's life; and when to ask the CA again.
local function renewal(c, pem)
  local info = tls.certificate_info(pem)
  local from, to = protocol.utc_seconds(info.not_before), protocol.utc_seconds(info.not_after)
  local due = from + (to - from) * 2 / 3
  local recheck, id
  if c then
    local start, finish, retry, cert_id = c:renewal_info(pem)
    if start then
      local fraction = crypto.random(2):byte(1) / 255
      due = start + (finish - start) * fraction
      recheck, id = retry, cert_id
    end
  end
  return due, math.min(recheck or 21600, 21600), id
end

-- Obtains a certificate for cfg.domains with `solver`: the chain and key
-- PEM, cached; or nil, message, code.
local function obtain(cfg, c, solver, replaces)
  local key = crypto.ecdsa.keypair("P-256")
  local chain, message, code = c:order(cfg.domains, key, solver, {
    contact = cfg.email,
    timeout = cfg.timeout,
    replaces = replaces,
  })
  if not chain then return nil, message, code end
  local name = set_name(cfg)
  local ok
  ok, message = write_cached(cfg, name .. ".key", key:pem())
  if ok then ok, message = write_cached(cfg, name .. ".crt", chain) end
  if not ok then cfg.log("error", "the certificate could not be cached: " .. tostring(message)) end
  return chain, key:pem()
end

-- HTTP-01: a small server on `port` that answers the CA's requests and
-- sends everything else to HTTPS. -> the app, its port (once listening).
---@return std.http.app|nil app, integer|string|nil port_or_message, std.async.Task|string|nil task_or_code
local function challenge_server(cfg, tokens)
  local server = require("@std.http.server")
  local app = server.app({ name = "acme" })
  app:get("/.well-known/acme-challenge/:token", function(c)
    local answer = tokens[c:param("token")]
    if not answer then return c:status(404):text("not found") end
    return c:text(answer)
  end)
  app:all("/*", function(c)
    local host = (c:hostname() or cfg.domains[1]):gsub(":%d+$", "")
    return c:redirect("https://" .. host .. c:original_url(), 301)
  end)
  local ready, port = async.event(), nil
  app:on("listen", function(info)
    port = info.addresses[1].port
    ready:set()
  end)
  local failure
  local task = async.spawn({ detached = true }, function()
    local ok, message = app:listen(cfg.http_port, { banner = false, workers = 1, reload_signal = false })
    if not ok then
      failure = message
      ready:set()
    end
  end)
  ready:wait()
  if failure then return nil, "acme: the HTTP-01 server cannot listen: " .. tostring(failure), "address_in_use" end
  return app, port, task
end

---The options of [`obtain`].
---@class std.http.acme.obtain_options
---@field domains string[] the names of the certificate, from 1 to 100; wildcards are refused
---@field email? string|string[] the contact addresses of the account; default nil: none
---@field cache? string the directory of the account and the result, which are private files; default nil: none
---@field directory? string the ACME directory, an `https` URL; default Let's Encrypt
---@field staging? boolean uses Let's Encrypt's staging CA when `directory` is nil; default false
---@field challenge? "http-01" the challenge that proves the names; default `"http-01"`
---@field http_port? integer the port of the HTTP-01 server; default 80
---@field ca? string|string[] the CA certificates that trust the directory, as paths or PEM text; default nil: the system's roots
---@field timeout? number seconds to wait for the CA; default 300

---A certificate for `domains`, obtained now (a script's or a test's way;
---a server uses `acme.tls`): the chain and the key, PEM. The HTTP-01
---challenge is answered on `http_port` (80) by a server of its own while
---it runs. With `cache`, the account is kept there (and the result).
---
---```lua no-run
---local cert, key = assert(acme.obtain({domains = {"example.com"}, email = "ops@example.com",
---                                       challenge = "http-01", cache = "certs/"}))
---```
---@param opts std.http.acme.obtain_options
---@return string|nil cert
---@return string? key_or_message
---@return string? code
function acme.obtain(opts)
  local cfg = check(opts, "obtain")
  if opts.challenge == nil then cfg.challenge = "http-01" end
  if cfg.challenge ~= "http-01" then bad("obtain", 'challenge: only "http-01" (tls-alpn-01 needs acme.tls)') end
  local c, message, code = client_for(cfg)
  if not c then return nil, message, code end
  local tokens = {}
  local app, failure_message, failure_code = challenge_server(cfg, tokens)
  if not app then return nil, failure_message --[[@as string]], failure_code --[[@as string]] end
  local solver = {
    type = "http-01",
    present = function(_, token, ka) tokens[token] = ka end,
    cleanup = function(_, token) tokens[token] = nil end,
  }
  local ok, chain, key, failure = pcall(obtain, cfg, c, solver)
  app:shutdown(1)
  if not ok then error(chain, 0) end
  return chain, key, failure
end

-- Serving -----------------------------------------------------------------------------

---A server's certificates from an ACME CA (`listen`'s `tls`).
---@class std.http.acme_tls
---@field package cfg table
---@field package ready table
---@field package tokens table<string, string>
---@field package challenges table
---@field package settings table?
---@field package configure function?
---@field package http_app table?
---@field package http_port integer?
---@field package cert string?
---@field package key string?
---@field package issued boolean?
local Manager = {}
Manager.__index = Manager

---The options of [`tls`].
---@class std.http.acme.tls_options
---@field domains string[] the names of the certificate, from 1 to 100; wildcards are refused
---@field email? string|string[] the contact addresses of the account; default nil: none
---@field cache? string the directory of the account and the certificates, which are private files; default nil: none
---@field directory? string the ACME directory, an `https` URL; default Let's Encrypt
---@field staging? boolean uses Let's Encrypt's staging CA when `directory` is nil; default false
---@field challenge? "tls-alpn-01"|"http-01" the challenge that proves the names; default `"tls-alpn-01"`
---@field http_port? integer the port of the HTTP-01 server, which also sends plain HTTP to HTTPS; default 80
---@field ca? string|string[] the CA certificates that trust the directory, as paths or PEM text; default nil: the system's roots
---@field timeout? number seconds to wait for the CA; default 300
---@field log? fun(level: string, message: string) receives what happens, at the levels `"info"` and `"error"`; default nil: errors go to stderr

---Certificates for `listen`'s `tls`, from an ACME CA (Let's Encrypt;
---`staging = true` for its staging CA, `directory` for another): the
---server starts at once (with the cached certificate, or a temporary
---self-signed one) and the certificate is obtained, cached in `cache`
---(private files) and renewed in the background (when the CA's renewal
---information says, or two thirds into its life), replaced without a
---restart. Challenges: `"tls-alpn-01"` (default; on the server's own
---port, which must be 443 for the CA) or `"http-01"` (a server of its own
---on `http_port`, 80, that also sends plain HTTP to HTTPS). One worker
---only. `log(level, message)` receives what happens ("info", "error";
---errors go to stderr by default).
---
---```lua no-run
---# local app ---@type any
---local acme = require("@std.http.acme")
---assert(app:listen(":443", {tls = acme.tls({domains = {"example.com", "www.example.com"},
---                                           email = "ops@example.com", cache = "/var/lib/app/certs"})}))
---```
---@param opts std.http.acme.tls_options
---@return std.http.acme_tls
function acme.tls(opts)
  local cfg = check(opts, "tls")
  return setmetatable({ cfg = cfg, _acme = true, challenges = {}, tokens = {}, ready = async.event() }, Manager)
end

--- Waits until a certificate from the CA is in use.
---
--- # Examples
---
--- ```lua no-run
--- # local tls_config ---@type std.http.acme_tls
--- assert(tls_config:wait(60))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when no certificate arrives in time.
---@param timeout? number the seconds to wait; waits without a limit when nil
---@return true|nil done `true` when the CA's certificate is in use
---@return string? message why it failed
---@return string? code `timeout`, see Errors
function Manager:wait(timeout)
  if timeout then
    local ok, _, code = async.timeout(timeout, function() self.ready:wait() end)
    if not ok and code then return nil, "acme: no certificate yet", "timeout" end
    return true
  end
  self.ready:wait()
  return true
end

-- The server's configuration with the current certificate and challenges.
local function apply(self)
  local alpn_certs
  if next(self.challenges) then alpn_certs = { ["acme-tls/1"] = self.challenges } end
  local config, message, code = self.configure({ cert = self.cert, key = self.key, alpn_certs = alpn_certs })
  if not config then return nil, message, code end
  self.settings.tls_config = config
  return true
end

-- The loop that obtains and renews, until the server closes.
local function manage(self)
  local cfg, settings = self.cfg, self.settings
  local c
  local backoff = 60
  local replaces
  while not settings.closing do
    local wait
    if not self.issued then
      local message, code
      if not c then c, message, code = client_for(cfg) end
      local chain, key
      if c then
        local solver
        if cfg.challenge == "http-01" then
          solver = {
            type = "http-01",
            present = function(_, token, ka) self.tokens[token] = ka end,
            cleanup = function(_, token) self.tokens[token] = nil end,
          }
        else
          solver = {
            type = "tls-alpn-01",
            present = function(domain, _, ka)
              local challenge_key = crypto.ecdsa.keypair("P-256")
              local cert = assert(tls.certificate({
                key = challenge_key,
                names = { domain },
                days = 7,
                acme_identifier = crypto.hash("sha256", ka, { raw = true }),
              }))
              self.challenges[domain] = { cert = cert, key = challenge_key:pem() }
              assert(apply(self))
            end,
            cleanup = function(domain)
              self.challenges[domain] = nil
              apply(self)
            end,
          }
        end
        -- (a bug or a refused write must not end the loop: it is
        -- logged and tried again later)
        local ran
        ran, chain, key, code = pcall(obtain, cfg, c, solver, replaces)
        if not ran then
          if async.is_cancelled(chain) then error(chain, 0) end
          chain, key, code = nil, tostring(chain), "invalid"
        end
        if not chain then message = key end
      end
      if chain then
        self.cert, self.key, self.issued, backoff = chain, key, true, 60
        local ok, m = apply(self)
        if ok then
          cfg.log("info", "certificate obtained for " .. table.concat(cfg.domains, ", "))
          self.ready:set()
        else
          cfg.log("error", "the new certificate cannot be served: " .. tostring(m))
        end
      else
        cfg.log("error", ("obtaining the certificate failed (%s); again in %d s"):format(tostring(message),
          backoff))
        wait = backoff
        backoff = math.min(backoff * 2, 21600)
        if code == "invalid" then c = nil end
      end
    end
    if not wait then
      local due, recheck, id = renewal(c, self.cert)
      local now = os.time()
      if due <= now then
        self.issued, replaces = false, id
        wait = 0
      else
        wait = math.min(due - now, recheck)
      end
    end
    -- Sleeps in short steps, so a closing server is noticed.
    local wake = time.monotonic() + wait
    while not settings.closing and time.monotonic() < wake do
      time.sleep(math.min(1, wake - time.monotonic()))
    end
  end
  if self.http_app then self.http_app:shutdown(1) end
end

--- Attaches the manager to the server that is starting: the first configuration,
--- and the task that keeps it current.
---
--- The server calls it from `listen`, once for each `tls` option. The workers
--- must be 1, because the CA's challenges reach one process.
---
--- # Examples
---
--- ```lua no-run
--- # local tls_config ---@type std.http.acme_tls
--- # local settings ---@type table
--- # local configure ---@type fun(opts: table): table
--- local done = tls_config:attach(settings, configure) --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `invalid` when the workers are not 1, or when
--- the manager already serves a server.
---@param settings table the server's settings, with its `workers`
---@param configure fun(opts: table): table makes a configuration from @std.tls's server options
---@return true|nil done `true` when the manager is attached
---@return string|integer|nil message why it failed
---@return std.async.Task|string|nil code `invalid`, see Errors
function Manager:attach(settings, configure)
  local cfg = self.cfg
  if settings.workers ~= 1 then
    return nil, "acme: one worker only (workers = 1): the CA's challenges reach one process", "invalid"
  end
  if self.settings then return nil, "acme: this acme.tls already serves a server", "invalid" end
  self.settings, self.configure = settings, configure
  local name = set_name(cfg)
  local cert, key = read_cached(cfg, name .. ".crt"), read_cached(cfg, name .. ".key")
  if cert and key and usable(cfg, cert) then
    self.cert, self.key, self.issued = cert, key, true
    self.ready:set()
  else
    -- Until the CA answers: a self-signed certificate for the names.
    local temp = crypto.ecdsa.keypair("P-256")
    self.cert = assert(tls.certificate({ key = temp, names = cfg.domains, days = 7 }))
    self.key = temp:pem()
  end
  local ok, message, code = apply(self)
  if not ok then return nil, message, code end
  if cfg.challenge == "http-01" then
    local app, port, failure = challenge_server(cfg, self.tokens)
    if not app then return nil, port, failure end
    self.http_app, self.http_port = app, tonumber(port)
  end
  ---@private
  self.task = async.spawn({ detached = true, name = "acme" }, function()
    local ran, err = pcall(manage, self)
    if not ran and not async.is_cancelled(err) then cfg.log("error", tostring(err)) end
  end)
  return true
end

--- Returns the port of the HTTP-01 challenge server, once `listen` has started it.
---
--- It is `nil` before that, and for the TLS-ALPN-01 challenge.
---
--- # Examples
---
--- ```lua no-run
--- # local tls_config ---@type std.http.acme_tls
--- local port = tls_config:http01_port() --> 80
--- ```
---@return integer? port the port of the challenge server, or `nil`
function Manager:http01_port() return self.http_port end

return acme
