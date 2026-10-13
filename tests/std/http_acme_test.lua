-- @std.http.acme (docs/specs/std-http.md, "ACME") against a small ACME CA
-- written here with @std.http itself: it checks every JWS (ES256, nonces,
-- URLs, the account's key), validates HTTP-01 by fetching the token and
-- TLS-ALPN-01 by a handshake that must choose acme-tls/1, and issues
-- certificates from requests with @std.tls. Pebble (Let's Encrypt's test
-- CA) is tried by hand.
local async = require("@std.async")
local acme = require("@std.http.acme")
local client = require("@std.http.client")
local crypto = require("@std.crypto")
local encoding = require("@std.encoding")
local fs = require("@std.fs")
local json = require("@std.json")
local server = require("@std.http.server")
local test = require("@std.test")
local tls = require("@std.tls")

local TLS = "tests/std/tls_data/"
local function b64(s) return encoding.base64.encode(s, {url = true, padding = false}) end
local function unb64(s) return encoding.base64.decode(s, {url = true}) end

local running = {}
test.after_each(function()
    for i = #running, 1, -1 do running[i]() end
    running = {}
end)

local function start(app, opts)
    local ready, port = async.event(), nil
    app:on("listen", function(info) port = info.addresses[1].port ready:set() end)
    local failure
    local task = async.spawn(function()
        local ok, message = app:listen("127.0.0.1:0", opts)
        if not ok then failure = message ready:set() end
    end)
    ready:wait()
    assert(not failure, failure)
    running[#running + 1] = function() app:shutdown(1) task:wait() end
    return port
end

local DIR = assert(fs.temp_dir())
test.after_all(function() fs.remove(DIR, {recursive = true}) end)
local count = 0
local function cache_dir()
    count = count + 1
    return DIR .. "/cache" .. count
end

-- The test CA ---------------------------------------------------------------------

local SPKI_P256 = encoding.hex.decode("3059301306072a8648ce3d020106082a8648ce3d030107034200")

local function thumbprint(jwk)
    return b64(crypto.hash("sha256", ('{"crv":"P-256","kty":"EC","x":"%s","y":"%s"}'):format(jwk.x, jwk.y),
                           {raw = true}))
end

local function new_ca()
    local ca_key = crypto.ecdsa.keypair("P-256")
    local ca = {
        key = ca_key,
        cert = assert(tls.certificate({key = ca_key, subject = "CN=Luna Test ACME CA", ca = true, days = 30})),
        nonces = {}, accounts = {}, orders = {}, authzs = {}, n = 0,
        http_port = nil,          -- where HTTP-01 tokens are fetched
        tls_port = nil,           -- where TLS-ALPN-01 handshakes go
        validations = {},         -- the kinds validated, in order
        days = 90, window = nil,  -- certificates' life; ARI's window (a function of the serial)
        replaced = {},            -- `replaces` of new orders
    }
    local app = server.app()
    local base
    local function nonce()
        ca.n = ca.n + 1
        local n = b64(crypto.random(12)) .. ca.n
        ca.nonces[n] = true
        return n
    end
    local function problem(c, status, kind, detail)
        c:set_header("Replay-Nonce", nonce())
        return c:status(status):set_header("Content-Type", "application/problem+json")
            :text(json.encode({type = "urn:ietf:params:acme:error:" .. kind, detail = detail}))
    end
    -- A request's JWS, checked: its payload (a table, or "" for POST-as-GET) and account.
    local function verify(c)
        local body = json.decode(c:body())
        local header = json.decode(unb64(body.protected))
        if not ca.nonces[header.nonce] then return nil, "badNonce" end
        ca.nonces[header.nonce] = nil
        if header.url ~= base .. c:path() then return nil, "unauthorized" end
        if header.alg ~= "ES256" then return nil, "badSignatureAlgorithm" end
        local jwk = header.jwk
        local account
        if not jwk then
            account = ca.accounts[header.kid]
            if not account then return nil, "accountDoesNotExist" end
            jwk = account.jwk
        end
        local public = assert(crypto.load_key(SPKI_P256 .. "\4" .. unb64(jwk.x) .. unb64(jwk.y)))
        if not public:verify(body.protected .. "." .. body.payload, unb64(body.signature), {hash = "sha256",
                                                                                         format = "raw"}) then
            return nil, "malformed"
        end
        local payload = body.payload == "" and "" or json.decode(unb64(body.payload))
        return payload, jwk, account
    end
    local function post(path, handler)
        app:post(path, function(c)
            local payload, jwk, account = verify(c)
            if not payload then return problem(c, 400, jwk, "the JWS does not verify") end
            c:set_header("Replay-Nonce", nonce())
            return handler(c, payload, jwk, account)
        end)
    end
    app:get("/dir", function(c)
        return c:json({newNonce = base .. "/nonce", newAccount = base .. "/account", newOrder = base .. "/order",
                       renewalInfo = base .. "/renewal-info"})
    end)
    app:head("/nonce", function(c) return c:set_header("Replay-Nonce", nonce()):status(200):text("") end)
    post("/account", function(c, payload, jwk)
        assert(payload.termsOfServiceAgreed == true)
        local tp = thumbprint(jwk)
        for kid, a in pairs(ca.accounts) do
            if a.thumbprint == tp then return c:set_header("Location", kid):json({status = "valid"}) end
        end
        local kid = base .. "/acct/" .. tostring(#ca.accounts + 1) .. tp:sub(1, 6)
        ca.accounts[kid] = {jwk = jwk, thumbprint = tp, contact = payload.contact}
        return c:status(201):set_header("Location", kid):json({status = "valid", contact = payload.contact})
    end)
    post("/order", function(c, payload, _, account)
        if not account then return problem(c, 400, "malformed", "no account") end
        local id = #ca.orders + 1
        local order = {status = "pending", identifiers = payload.identifiers, authorizations = {},
                       finalize = base .. "/finalize/" .. id, account = account}
        ca.replaced[#ca.replaced + 1] = payload.replaces or false
        for _, ident in ipairs(payload.identifiers) do
            local a = #ca.authzs + 1
            ca.authzs[a] = {status = "pending", identifier = ident, token = b64(crypto.random(16)), account = account}
            order.authorizations[#order.authorizations + 1] = base .. "/authz/" .. a
        end
        ca.orders[id] = order
        return c:status(201):set_header("Location", base .. "/order/" .. id):json(order)
    end)
    local function authz_doc(a)
        local z = ca.authzs[a]
        return {status = z.status, identifier = z.identifier, challenges = {
            {type = "http-01", url = base .. "/chall/" .. a .. "/http", token = z.token, status = z.status},
            {type = "tls-alpn-01", url = base .. "/chall/" .. a .. "/alpn", token = z.token, status = z.status},
        }}
    end
    post("/authz/:a", function(c) return c:json(authz_doc(tonumber(c:param("a")))) end)
    post("/chall/:a/:kind", function(c, _, _, account)
        local a = tonumber(c:param("a"))
        local z = ca.authzs[a]
        local expected = z.token .. "." .. account.thumbprint
        local kind = c:param("kind")
        local ok
        if kind == "http" then
            local res = client.fetch(("http://localhost:%d/.well-known/acme-challenge/%s"):format(ca.http_port,
                                                                                                z.token))
            ok = res and res.status == 200 and res:body() == expected
        else
            -- Mbed TLS refuses the certificate's critical acmeIdentifier: a
            -- handshake that chose acme-tls/1 and failed on that extension
            -- is the server serving the challenge's certificate.
            local conn, message = tls.connect("localhost", ca.tls_port, {alpn = {"acme-tls/1"}, insecure = true,
                                                                         timeout = 5})
            if conn then conn:close() end
            ok = not conn and message:find("0062", 1, true) ~= nil
        end
        ca.validations[#ca.validations + 1] = kind
        z.status = ok and "valid" or "invalid"
        for _, order in ipairs(ca.orders) do
            local all = true
            for _, url in ipairs(order.authorizations) do
                local n = tonumber(url:match("(%d+)$"))
                if ca.authzs[n].status ~= "valid" then all = false end
                if ca.authzs[n].status == "invalid" then order.status = "invalid" end
            end
            if all and order.status == "pending" then order.status = "ready" end
        end
        return c:json({type = kind == "http" and "http-01" or "tls-alpn-01", status = "processing"})
    end)
    post("/finalize/:o", function(c, payload)
        local o = tonumber(c:param("o"))
        local order = ca.orders[o]
        if order.status ~= "ready" then return problem(c, 403, "orderNotReady", "not ready") end
        local csr = unb64(payload.csr)
        local info = assert(tls.csr_info(csr))
        local names = {}
        for _, ident in ipairs(order.identifiers) do names[#names + 1] = ident.value end
        test.eq(info.names, names)
        order.chain = assert(tls.certificate({csr = csr, issuer = {cert = ca.cert, key = ca.key}, names = names,
                                              days = ca.days})) .. ca.cert
        order.status = "valid"
        order.certificate = base .. "/cert/" .. o
        return c:json(order)
    end)
    post("/order/:o", function(c) return c:json(ca.orders[tonumber(c:param("o"))]) end)
    post("/cert/:o", function(c)
        return c:set_header("Content-Type", "application/pem-certificate-chain"):text(ca.orders[tonumber(c:param("o"))].chain)
    end)
    app:get("/renewal-info/:id", function(c)
        local now = os.time()
        local start, finish = now + 30 * 86400, now + 31 * 86400
        if ca.window then start, finish = ca.window(c:param("id")) end
        local function iso(t) return os.date("!%Y-%m-%dT%H:%M:%SZ", t) end
        return c:set_header("Retry-After", "3600"):json({suggestedWindow = {start = iso(start), ["end"] = iso(finish)}})
    end)
    local port = start(app, {tls = {cert = TLS .. "server.pem", key = TLS .. "server.key"}})
    base = ("https://localhost:%d"):format(port)
    ca.directory = base .. "/dir"
    return ca
end

-- A site served with acme.tls by `ca`: its manager and port.
local function site(ca, opts)
    local o = {domains = {"localhost"}, email = "ops@example.com", directory = ca.directory, ca = TLS .. "ca.pem",
               cache = cache_dir(), log = function() end}
    for k, v in pairs(opts or {}) do o[k] = v end
    local manager = acme.tls(o)
    local app = server.app()
    app:get("/", function(c) return c:text("secured") end)
    local port = start(app, {tls = manager})
    ca.tls_port = port
    ca.http_port = manager:http01_port()
    return manager, port, o
end

-- The certificate a client sees at `port` when it trusts the test CA.
local function served(ca, port)
    local conn = assert(tls.connect("localhost", port, {ca = ca.cert, timeout = 5}))
    local info = conn:peer_certificate()
    conn:close()
    return info
end

test("HTTP-01: the server starts at once, then serves the CA's certificate", function()
    local ca = new_ca()
    local manager, port, o = site(ca, {challenge = "http-01", http_port = 0})
    -- before the CA answers: a temporary self-signed certificate
    assert(manager:wait(20))
    local info = served(ca, port)
    test.eq({info.issuer, info.sans}, {"CN=Luna Test ACME CA", {"localhost"}})
    test.eq(ca.validations, {"http"})
    local res = assert(client.new({tls = {ca = ca.cert}}):fetch(("https://localhost:%d/"):format(port)))
    test.eq(res:body(), "secured")
    -- the HTTP-01 server sends plain HTTP to HTTPS
    res = assert(client.fetch(("http://localhost:%d/page?x=1"):format(manager:http01_port()), {redirects = 0}))
    test.eq({res.status, res.headers.location}, {301, "https://localhost/page?x=1"})
    -- the account, the key and the certificate are cached, private
    for _, name in ipairs({"account.key", "account.json", "localhost.key", "localhost.crt"}) do
        test.eq(assert(fs.stat(o.cache .. "/" .. name)).mode, "600", name)
    end
end)

test("TLS-ALPN-01: the challenge is answered on the server's own port", function()
    local ca = new_ca()
    local manager, port = site(ca)
    assert(manager:wait(20))
    test.eq(ca.validations, {"alpn"})
    test.eq(served(ca, port).issuer, "CN=Luna Test ACME CA")
end)

test("a cached certificate is served without asking the CA again", function()
    local ca = new_ca()
    local first, _, o = site(ca, {challenge = "http-01", http_port = 0})
    assert(first:wait(20))
    local orders = #ca.orders
    local second, port = site(ca, {challenge = "http-01", http_port = 0, cache = o.cache})
    assert(second:wait(1))
    test.eq(#ca.orders, orders)
    test.eq(served(ca, port).issuer, "CN=Luna Test ACME CA")
end)

test("renewal: ARI's window says when; the new certificate replaces the old while serving", function()
    local ca = new_ca()
    local first_serial
    ca.window = function(id)
        local now = os.time()
        if not first_serial then first_serial = id end
        if id == first_serial then return now - 7200, now - 3600 end   -- renew now
        return now + 86400, now + 2 * 86400
    end
    local manager, port = site(ca)
    assert(manager:wait(20))
    local deadline = os.time() + 20
    while #ca.orders < 2 and os.time() < deadline do async.sleep(0.1) end
    test.eq(#ca.orders, 2)
    test.eq(ca.replaced, {false, first_serial})
    deadline = os.time() + 20
    local second
    while os.time() < deadline do
        if ca.orders[2].chain then
            second = assert(tls.certificate_info(ca.orders[2].chain))
            if served(ca, port).sha256 == second.sha256 then break end
        end
        async.sleep(0.1)
    end
    test.eq(served(ca, port).sha256, second.sha256)
end)

test("a refused challenge is retried later and logged; the server keeps serving", function()
    local ca = new_ca()
    local logged = {}
    local manager, port = site(ca, {challenge = "http-01", http_port = 0,
                                    log = function(level, message) logged[#logged + 1] = level .. ": " .. message end})
    ca.http_port = 1   -- the CA fetches the wrong port: the challenge fails
    -- (the CA's answer may take a while under an emulator: wait for the log)
    for _ = 1, 600 do
        if logged[1] then break end
        async.sleep(0.05)
    end
    assert(logged[1] and logged[1]:find("^error: obtaining the certificate failed"), logged[1])
    local _, _, code = manager:wait(0.1)
    test.eq(code, "timeout")
    -- still serving, with the temporary certificate
    local conn = assert(tls.connect("localhost", port, {insecure = true, timeout = 5}))
    test.eq(conn:peer_certificate().issuer, "CN=localhost")
    conn:close()
end)

test("acme.obtain: a certificate for a script", function()
    local ca = new_ca()
    -- a free port for the HTTP-01 server, so the CA knows where to look
    local net = require("@std.net")
    local probe = assert(net.tcp.listen("127.0.0.1", 0))
    local _, port = probe:address()
    probe:close()
    ca.http_port = port
    local cert, key = assert(acme.obtain({domains = {"localhost"}, directory = ca.directory, ca = TLS .. "ca.pem",
                                          http_port = port, cache = cache_dir()}))
    test.eq(assert(tls.certificate_info(cert)).issuer, "CN=Luna Test ACME CA")
    assert(key:find("PRIVATE KEY", 1, true))
end)

test("bad arguments", function()
    test.raises(function() acme.tls({}) end, "domains")
    test.raises(function() acme.tls({domains = {"bad name"}}) end, "not a host name")
    test.raises(function() acme.tls({domains = {"*.example.com"}}) end, "dns-01")
    test.raises(function() acme.tls({domains = {"example.com"}, challenge = "dns-01"}) end, "challenge")
    test.raises(function() acme.tls({domains = {"example.com"}, directory = "http://ca"}) end, "https URL")
    test.raises(function() acme.tls({domains = {"example.com"}, email = "nope"}) end, "not an address")
    test.raises(function() acme.tls({domains = {"example.com"}, color = 1}) end, "unknown option")
    local app = server.app()
    local ok, message = app:listen("127.0.0.1:0", {tls = acme.tls({domains = {"example.com"}}), workers = 2})
    test.eq(ok, nil)
    assert(message:find("one worker only", 1, true), message)
end)
