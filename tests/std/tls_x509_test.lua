-- @std.tls's certificates (docs/specs/std-tls.md, "Certificates"): CSRs,
-- self-signed and CA-signed certificates written by the crypto core, served
-- and verified by this module; certificates chosen by ALPN (ACME's
-- acme-tls/1) and replaced while a server runs.
local async = require("@std.async")
local crypto = require("@std.crypto")
local encoding = require("@std.encoding")
local test = require("@std.test")
local tls = require("@std.tls")

-- Serves `count` clients on `server`, each answering its certificate's
-- subject alternative names. -> port
local function serve(server, count)
    local _, port = server:address()
    async.spawn(function()
        for _ = 1, count do
            local conn = server:accept({timeout = 20})
            if conn then
                conn:write((conn:alpn() or "none") .. "\n")
                conn:close()
            end
        end
        server:close()
    end)
    return port
end

local function peer(port, opts)
    local o = {timeout = 10}
    for k, v in pairs(opts) do o[k] = v end
    local conn, message, code = tls.connect("localhost", port, o)
    if not conn then return nil, message, code end
    local cert = conn:peer_certificate()
    local line = conn:read_line({timeout = 10})
    conn:close()
    return cert, line
end

local key = crypto.ecdsa.keypair("P-256")

test("a self-signed certificate serves and verifies", function()
    local cert = assert(tls.certificate({key = key, names = {"localhost", "127.0.0.1", "::1"}, days = 1}))
    assert(cert:find("-----BEGIN CERTIFICATE-----", 1, true))
    local port = serve(assert(tls.listen("127.0.0.1", 0, {cert = cert, key = key:pem()})), 1)
    local info = assert(peer(port, {ca = cert}))
    test.eq({info.subject, info.sans}, {"CN=localhost", {"localhost", "127.0.0.1", "::1"}})
end)

test("a CA signs a request; clients that trust the CA accept the leaf", function()
    local ca_key = crypto.ecdsa.keypair("P-256")
    local ca = assert(tls.certificate({key = ca_key, subject = "CN=Luna Test CA,O=Luna", ca = true, days = 10}))
    local leaf_key = crypto.ecdsa.keypair("P-256")
    local csr = assert(tls.csr({key = leaf_key, names = {"localhost", "www.example.test"}}))
    test.eq(assert(tls.csr_info(csr)), {names = {"localhost", "www.example.test"}, subject = "CN=localhost"})
    local leaf = assert(tls.certificate({csr = csr, issuer = {cert = ca, key = ca_key}, names = {"localhost"}}))
    local port = serve(assert(tls.listen("127.0.0.1", 0, {cert = leaf, key = leaf_key:pem()})), 2)
    local info = assert(peer(port, {ca = ca}))
    test.eq({info.issuer, info.sans}, {"CN=Luna Test CA, O=Luna", {"localhost"}})
    -- a client that trusts something else refuses it
    local other = assert(tls.certificate({key = crypto.ecdsa.keypair("P-256"), ca = true}))
    local _, _, code = peer(port, {ca = other})
    test.eq(code, "certificate")
end)

test("RSA keys, and requests whose signature does not verify", function()
    local rsa = crypto.rsa.keypair(2048)
    local cert = assert(tls.certificate({key = rsa, names = {"localhost"}}))
    local port = serve(assert(tls.listen("127.0.0.1", 0, {cert = cert, key = rsa:pem()})), 1)
    assert(peer(port, {ca = cert}))
    local csr = assert(tls.csr({key = key, names = {"a.example"}}))
    local body = csr:match("%-\n(.-)\n%-")
    local raw = assert(encoding.base64.decode((body:gsub("\n", ""))))
    -- flip a byte of the signature (the end of the DER)
    local broken = raw:sub(1, -2) .. string.char((raw:byte(-1) + 1) % 256)
    local _, message, code = tls.csr_info(broken)
    test.eq(code, "invalid")
    assert(message:find("signature", 1, true), message)
end)

test("ALPN certificates: a client that chose the protocol gets its own", function()
    local usual = assert(tls.certificate({key = key, names = {"localhost"}}))
    local special_key = crypto.ecdsa.keypair("P-256")
    local special = assert(tls.certificate({key = special_key, names = {"localhost"}, days = 1}))
    local server = assert(tls.listen("127.0.0.1", 0, {
        cert = usual, key = key:pem(), alpn = {"h2", "http/1.1"},
        alpn_certs = {["x-special"] = {localhost = {cert = special, key = special_key:pem()}}},
    }))
    local port = serve(server, 3)
    local info, line = assert(peer(port, {ca = special, alpn = {"x-special"}}))
    test.eq(line, "x-special")
    local _, _, code = peer(port, {ca = usual, alpn = {"x-special"}})
    test.eq(code, "certificate")
    info, line = assert(peer(port, {ca = usual, alpn = {"h2"}}))
    test.eq(line, "h2")
end)

test("an acme-tls/1 certificate (critical acmeIdentifier) is served for its protocol", function()
    -- Mbed TLS's client refuses a certificate with an extension it does not
    -- know: the client sees the server chose it (the handshake fails on the
    -- certificate, not before), and other protocols get the usual one.
    local usual = assert(tls.certificate({key = key, names = {"localhost"}}))
    local digest = crypto.hash("sha256", "token.thumbprint", {raw = true})
    local challenge = assert(tls.certificate({key = key, names = {"localhost"}, acme_identifier = digest, days = 1}))
    local server = assert(tls.listen("127.0.0.1", 0, {
        cert = usual, key = key:pem(),
        alpn_certs = {["acme-tls/1"] = {localhost = {cert = challenge, key = key:pem()}}},
    }))
    local port = serve(server, 2)
    local _, message = peer(port, {ca = challenge, alpn = {"acme-tls/1"}})
    -- the client's parse error for an unknown critical extension
    -- (X509 invalid extensions + ASN.1 unexpected tag, 0x0062 shown)
    assert(message:find("0062", 1, true), message)
    assert(peer(port, {ca = usual}))
end)

test("acme-tls/1 for a name without a challenge certificate fails", function()
    local usual = assert(tls.certificate({key = key, names = {"localhost", "other.test"}}))
    local challenge = assert(tls.certificate({key = key, names = {"other.test"},
                                              acme_identifier = ("\0"):rep(32)}))
    local server = assert(tls.listen("127.0.0.1", 0, {
        cert = usual, key = key:pem(), alpn_certs = {["acme-tls/1"] = {["other.test"] = {cert = challenge, key = key:pem()}}},
    }))
    local port = serve(server, 1)
    local cert = peer(port, {ca = usual, alpn = {"acme-tls/1"}})
    test.eq(cert, nil)
end)

test("server:configure swaps certificates for the next handshakes", function()
    local old = assert(tls.certificate({key = key, names = {"localhost"}}))
    local new_key = crypto.ecdsa.keypair("P-256")
    local new = assert(tls.certificate({key = new_key, names = {"localhost"}}))
    local server = assert(tls.listen("127.0.0.1", 0, {cert = old, key = key:pem()}))
    local port = serve(server, 2)
    assert(peer(port, {ca = old}))
    assert(server:configure({cert = new, key = new_key:pem()}))
    local _, _, code = peer(port, {ca = old})
    test.eq(code, "certificate")
    test.raises(function() server:configure(42) end, "options or a tls.server_config expected")
end)

test("certificate_info reads what tls.certificate wrote", function()
    local ca_key = crypto.ecdsa.keypair("P-256")
    local ca = assert(tls.certificate({key = ca_key, ca = true, subject = "CN=Info CA"}))
    local digest = crypto.hash("sha256", "authz", {raw = true})
    local leaf = assert(tls.certificate({key = key, issuer = {cert = ca, key = ca_key}, names = {"a.test", "10.0.0.1"},
                                         acme_identifier = digest, not_before = 0, not_after = 86400}))
    local info = assert(tls.certificate_info(leaf))
    test.eq({info.subject, info.issuer, info.sans, info.not_before, info.not_after, info.acme_identifier},
            {"CN=a.test", "CN=Info CA", {"a.test", "10.0.0.1"}, "1970-01-01T00:00:00Z", "1970-01-02T00:00:00Z", digest})
    assert(info.serial:match("^%x+$") and #info.serial == 32, info.serial)
    assert(info.aki and #info.aki == 20)
    test.eq(assert(tls.certificate_info(ca)).acme_identifier, nil)
    local _, _, code = tls.certificate_info("-----BEGIN CERTIFICATE-----\nnope\n-----END CERTIFICATE-----\n")
    test.eq(code, "invalid")
end)

test("bad arguments", function()
    test.raises(function() tls.certificate({names = {"x"}}) end, "key or csr expected")
    test.raises(function() tls.certificate({csr = "x"}) end, "needs an issuer")
    test.raises(function() tls.certificate({key = key, acme_identifier = "short"}) end, "32 bytes")
    test.raises(function() tls.certificate({key = key, days = 1, not_after = 1}) end, "ends before it starts")
    test.raises(function() tls.csr({key = key, names = {}}) end, "names")
    test.raises(function() tls.csr({key = key, names = {"bad name"}}) end, "not a host name")
    local _, _, code = tls.certificate({key = "-----BEGIN PRIVATE KEY-----\nnope\n-----END PRIVATE KEY-----\n"})
    test.eq(code, "invalid")
end)
