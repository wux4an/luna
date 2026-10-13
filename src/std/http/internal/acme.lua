-- @std.http.acme's protocol (RFC 8555): an account, orders, challenges
-- and certificates, over @std.http.client, with JWS signed by an ECDSA
-- P-256 key (ES256). Internal: @std.http.acme drives it.

local client = require("@std.http.client")
local crypto = require("@std.crypto")
local encoding = require("@std.encoding")
local json = require("@std.json")
local time = require("@std.time")
local tls = require("@std.tls")

local M = {}

local function b64(data) return encoding.base64.encode(data, {url = true, padding = false}) end

local function fail(message, code) return nil, "acme: " .. message, code or "refused" end

-- Unix seconds of an RFC 3339 time in UTC ("2026-01-02T03:04:05Z", with or
-- without fractions or an offset of zero), or nil.
function M.utc_seconds(text)
    local y, mo, d, h, mi, s = tostring(text):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[Tt ](%d%d):(%d%d):(%d%d)")
    if not y then return nil end
    y, mo, d = tonumber(y), tonumber(mo), tonumber(d)
    -- days from the civil date (Howard Hinnant's algorithm)
    if mo <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * (mo + (mo > 2 and -3 or 9)) + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    local days = era * 146097 + doe - 719468
    return days * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(s)
end

-- The account key's JWK (its members in the order RFC 7638's thumbprint
-- needs) and thumbprint.
local function jwk_of(key)
    local der = key:der({public = true})
    local point = der:sub(-65)
    assert(point:byte(1) == 4, "acme: an uncompressed P-256 point expected")
    local x, y = b64(point:sub(2, 33)), b64(point:sub(34, 65))
    local text = ('{"crv":"P-256","kty":"EC","x":"%s","y":"%s"}'):format(x, y)
    return {crv = "P-256", kty = "EC", x = x, y = y}, b64(crypto.hash("sha256", text, {raw = true}))
end
M.jwk_of = jwk_of

---An ACME client of `directory` with the account key `key` (a @std.crypto
---ECDSA P-256 key). `opts.ca`: the roots to trust for the CA (tests).
---@class std.http.acme_client
---@field package directory_url string
---@field package key table
---@field package jwk table
---@field package thumbprint string
---@field package http table
---@field package nonces string[]
---@field package kid string?
---@field package dir table?
local Client = {}
Client.__index = Client

function M.new(directory, key, opts)
    opts = opts or {}
    local jwk, thumbprint = jwk_of(key)
    return setmetatable({directory_url = directory, key = key, jwk = jwk, thumbprint = thumbprint,
                         http = client.new({tls = opts.ca and {ca = opts.ca} or nil, timeout = opts.timeout or 30,
                                            http2 = false}),
                         nonces = {}, kid = opts.kid}, Client)
end

-- The CA's problem document as a message.
local function problem(res, what)
    local doc = res:json()
    local detail = type(doc) == "table" and (doc.detail or doc.type) or ("HTTP " .. res.status)
    local sub = type(doc) == "table" and doc.subproblems
    if type(sub) == "table" and sub[1] and sub[1].detail then detail = detail .. " (" .. tostring(sub[1].detail) .. ")" end
    return ("%s: %s"):format(what, tostring(detail)), type(doc) == "table" and doc.type
end

local function keep_nonce(self, res)
    local nonce = res.headers["replay-nonce"]
    if nonce and #self.nonces < 16 then self.nonces[#self.nonces + 1] = nonce end
end

function Client:directory()
    if self.dir then return self.dir end
    local res, message, code = self.http:fetch(self.directory_url)
    if not res then return fail(message, code) end
    if res.status ~= 200 then return fail(problem(res, "directory")) end
    local dir = res:json()
    if type(dir) ~= "table" or not dir.newNonce or not dir.newAccount or not dir.newOrder then
        return fail("the directory has no newNonce, newAccount or newOrder", "invalid")
    end
    self.dir = dir
    return dir
end

local function nonce(self)
    local n = table.remove(self.nonces)
    if n then return n end
    local dir, message, code = self:directory()
    if not dir then return nil, message, code end
    local res
    res, message, code = self.http:fetch(dir.newNonce, {method = "HEAD"})
    if not res then return fail(message, code) end
    local value = res.headers["replay-nonce"]
    if not value then return fail("the CA gave no nonce", "invalid") end
    return value
end

-- A signed POST of `payload` (a table, "" for POST-as-GET) to `url`; with
-- `use_jwk` the key itself is in the header (newAccount), else the
-- account's kid. -> response (any status), or nil, message, code.
function Client:post(url, payload, use_jwk, accept)
    for _ = 1, 3 do
        local n, message, code = nonce(self)
        if not n then return nil, message, code end
        local header = {alg = "ES256", nonce = n, url = url}
        if use_jwk then header.jwk = self.jwk else header.kid = self.kid end
        local protected = b64(json.encode(header))
        local body = payload == "" and "" or b64(type(payload) == "string" and payload or json.encode(payload))
        local signature = self.key:sign(protected .. "." .. body, {hash = "sha256", format = "raw"})
        local res
        res, message, code = self.http:fetch(url, {method = "POST", body = json.encode({protected = protected,
            payload = body, signature = b64(signature)}),
            headers = {["Content-Type"] = "application/jose+json", Accept = accept}})
        if not res then return fail(message, code) end
        keep_nonce(self, res)
        if res.status ~= 400 then return res end
        local doc = res:json()
        if not (type(doc) == "table" and doc.type == "urn:ietf:params:acme:error:badNonce") then return res end
        -- a stale nonce: again with the one this answer gave
    end
    return fail("the CA kept refusing nonces", "unavailable")
end

---Registers the account (or finds it: the same key is the same account)
---and keeps its URL. `contact`: e-mail addresses.
function Client:account(contact)
    if self.kid then return self.kid end
    local dir, message, code = self:directory()
    if not dir then return nil, message, code end
    local payload = {termsOfServiceAgreed = true}
    if contact and #contact > 0 then
        payload.contact = {}
        for i, address in ipairs(contact) do payload.contact[i] = "mailto:" .. address end
    end
    local res
    res, message, code = self:post(dir.newAccount, payload, true)
    if not res then return nil, message, code end
    if res.status ~= 200 and res.status ~= 201 then return fail(problem(res, "new account")) end
    self.kid = res.headers["location"]
    if not self.kid then return fail("the CA gave no account URL", "invalid") end
    return self.kid
end

-- Polls `url` (POST-as-GET) until `done(doc)` or `deadline`.
local function poll(self, url, done, deadline, what)
    local wait = 0.5
    while true do
        local res, message, code = self:post(url, "")
        if not res then return nil, message, code end
        if res.status ~= 200 then return fail(problem(res, what)) end
        local doc = res:json()
        if type(doc) ~= "table" then return fail(what .. ": not JSON", "invalid") end
        local finished, failure = done(doc)
        if finished then return doc end
        if failure then
            local detail = doc.error and (doc.error.detail or doc.error.type) or failure
            if doc.challenges then
                for _, ch in ipairs(doc.challenges) do
                    if ch.error then detail = ch.error.detail or ch.error.type break end
                end
            end
            return fail(("%s: %s"):format(what, tostring(detail)))
        end
        if time.monotonic() > deadline then return fail(what .. ": timed out", "timeout") end
        local after = tonumber(res.headers["retry-after"] or "")
        time.sleep(math.min(after or wait, 10))
        wait = math.min(wait * 2, 5)
    end
end

---Orders a certificate for `domains` and answers its challenges with
---`solver` ({type = "http-01"|"tls-alpn-01", present = fn(domain, token,
---key_authorization), cleanup = fn(domain, token)}); `key` is the
---certificate's key. -> the PEM chain, or nil, message, code.
function Client:order(domains, key, solver, opts)
    opts = opts or {}
    local deadline = time.monotonic() + (opts.timeout or 300)
    local _, message, code = self:account(opts.contact)
    if _ == nil then return nil, message, code end
    local identifiers = {}
    for i, d in ipairs(domains) do identifiers[i] = {type = "dns", value = d} end
    local payload = {identifiers = identifiers}
    if opts.replaces then payload.replaces = opts.replaces end
    local res
    res, message, code = self:post(self.dir.newOrder, payload)
    if not res then return nil, message, code end
    if res.status == 409 and opts.replaces then
        -- (the certificate was already replaced: order without saying so)
        payload.replaces = nil
        res, message, code = self:post(self.dir.newOrder, payload)
        if not res then return nil, message, code end
    end
    if res.status ~= 201 then return fail(problem(res, "new order")) end
    local order, order_url = res:json(), res.headers["location"]
    if type(order) ~= "table" or not order_url then return fail("new order: no order", "invalid") end
    local presented = {}
    local function cleanup()
        for _, p in ipairs(presented) do pcall(solver.cleanup, p[1], p[2]) end
    end
    for _, authz_url in ipairs(order.authorizations or {}) do
        res, message, code = self:post(authz_url, "")
        if not res then cleanup() return nil, message, code end
        if res.status ~= 200 then cleanup() return fail(problem(res, "authorization")) end
        local authz = res:json()
        if authz.status ~= "valid" then
            local challenge
            for _, ch in ipairs(authz.challenges or {}) do
                if ch.type == solver.type then challenge = ch end
            end
            local domain = authz.identifier and authz.identifier.value
            if not challenge then
                cleanup()
                return fail(("authorization of %s: no %s challenge offered"):format(tostring(domain), solver.type),
                            "invalid")
            end
            if type(challenge.token) ~= "string" or not challenge.token:match("^[%w_%-]+$") then
                cleanup()
                return fail("a challenge token that is not base64url", "invalid")
            end
            local key_authorization = challenge.token .. "." .. self.thumbprint
            local ok, err = pcall(solver.present, domain, challenge.token, key_authorization)
            if not ok then cleanup() return fail("presenting the challenge: " .. tostring(err), "invalid") end
            presented[#presented + 1] = {domain, challenge.token}
            res, message, code = self:post(challenge.url, "{}")
            if not res then cleanup() return nil, message, code end
            if res.status ~= 200 then cleanup() return fail(problem(res, "challenge")) end
            local done
            done, message, code = poll(self, authz_url, function(doc)
                if doc.status == "valid" then return true end
                if doc.status ~= "pending" and doc.status ~= "processing" then return false, doc.status end
            end, deadline, "authorization of " .. tostring(domain))
            if not done then cleanup() return nil, message, code end
        end
    end
    cleanup()
    -- Finalize with a request for the certificate's key.
    local csr_pem
    csr_pem, message, code = tls.csr({key = key, names = domains})
    if not csr_pem then return nil, message, code end
    local der = encoding.base64.decode(((csr_pem:match("%-%-%-%-%-\n(.-)\n%-%-%-%-%-") or ""):gsub("%s", "")))
    res, message, code = self:post(order.finalize, {csr = b64(der)})
    if not res then return nil, message, code end
    if res.status ~= 200 then return fail(problem(res, "finalize")) end
    order, message, code = poll(self, order_url, function(doc)
        if doc.status == "valid" and doc.certificate then return true end
        if doc.status ~= "processing" and doc.status ~= "ready" and doc.status ~= "pending" and doc.status ~= "valid" then
            return false, doc.status
        end
    end, deadline, "order")
    if not order then return nil, message, code end
    res, message, code = self:post(order.certificate, "", false, "application/pem-certificate-chain")
    if not res then return nil, message, code end
    if res.status ~= 200 then return fail(problem(res, "certificate")) end
    local chain = res:body()
    if not chain or not chain:find("-----BEGIN CERTIFICATE-----", 1, true) then
        return fail("the CA's certificate is not PEM", "invalid")
    end
    return chain
end

---ACME Renewal Information (RFC 9773) for the certificate `pem`: the
---window's start and end (Unix seconds) and when to ask again, or nil
---when the CA has none.
function Client:renewal_info(pem)
    local dir = self:directory()
    if not dir or not dir.renewalInfo then return nil end
    local info = tls.certificate_info(pem)
    if not info or not info.aki then return nil end
    local serial = info.serial:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)
    local id = b64(info.aki) .. "." .. b64(serial)
    local res = self.http:fetch(dir.renewalInfo:gsub("/$", "") .. "/" .. id)
    if not res or res.status ~= 200 then return nil end
    local doc = res:json()
    local window = type(doc) == "table" and doc.suggestedWindow
    local start = window and M.utc_seconds(window.start)
    local finish = window and M.utc_seconds(window["end"])
    if not start or not finish or finish < start then return nil end
    return start, finish, tonumber(res.headers["retry-after"] or ""), id
end

return M
