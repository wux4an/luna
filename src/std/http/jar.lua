-- @std.http.jar: cookie jars for the client and app:test (docs/specs/
-- std-http.md, decision 18): RFC 6265's storage model, a cookie's Domain
-- refused for a public suffix (the Public Suffix List, through
-- @std.http.internal.psl), Secure cookies only over HTTPS, the __Host- and
-- __Secure- prefixes enforced, and limits on what a server may store.

local cookies = require("@std.http.internal.cookies")
local fs = require("@std.fs")
local json = require("@std.json")
local net = require("@std.net")
local options = require("@std.http.internal.options")
local psl = require("@std.http.internal.psl")
local url = require("@std.url")

---@class std.http.jar_module
local M = {}

-- What one server may store: RFC 6265 §6.1's minimums, as browsers do.
local MAX_PER_DOMAIN, MAX_TOTAL, MAX_SIZE = 50, 3000, 4096

---A cookie jar.
---@class std.http.jar
---@field package list table[] the cookies, oldest first
---@field package file string?
local Jar = {}
Jar.__index = Jar

local function is_ip(host)
    return net.ip((host:gsub("^%[(.*)%]$", "%1"))) ~= nil
end

-- RFC 6265 §5.1.3: `host` domain-matches `domain`.
local function domain_match(host, domain)
    if host == domain then return true end
    return not is_ip(host) and #host > #domain and host:sub(-#domain - 1) == "." .. domain
end

-- RFC 6265 §5.1.4: the default path of a request path.
local function default_path(path)
    if path:sub(1, 1) ~= "/" then return "/" end
    local dir = path:match("^(.*)/")
    if not dir or dir == "" then return "/" end
    return dir
end

-- RFC 6265 §5.1.4: `request` path-matches `cookie`.
local function path_match(request, cookie)
    if request == cookie then return true end
    if request:sub(1, #cookie) ~= cookie then return false end
    return cookie:sub(-1) == "/" or request:sub(#cookie + 1, #cookie + 1) == "/"
end

local function expired(cookie, now)
    return cookie.expires ~= nil and cookie.expires <= now
end

local function save(self)
    if not self.file then return true end
    local persistent = {}
    for _, c in ipairs(self.list) do
        if c.expires then persistent[#persistent + 1] = c end
    end
    return fs.write(self.file, json.encode(persistent), {atomic = true, mode = "0600"})
end

local function check_url(u, func)
    local parsed = type(u) == "string" and url.parse(u)
    if not parsed or not parsed.hostname then error(("bad argument to 'jar:%s' (a URL expected)"):format(func), 3) end
    return parsed
end

---Stores what a Set-Cookie header of a response from `u` asks, when the
---rules allow it: true, or false when the cookie was refused.
---
---```lua
---j:set("https://example.com/login", "session=abc; Path=/; Secure; HttpOnly")
---```
---@param u string
---@param header string
---@return boolean
function Jar:set(u, header)
    local parsed = check_url(u, "set")
    local c = type(header) == "string" and cookies.parse_set(header)
    if not c or #c.name + #c.value > MAX_SIZE then return false end
    local host = parsed.hostname:lower()
    local secure_origin = parsed.scheme == "https"
    if c.secure and not secure_origin then return false end
    if c.domain then
        if psl.is_public(c.domain) then
            if c.domain ~= host then return false end
            c.domain = nil
        elseif not domain_match(host, c.domain) then
            return false
        end
    end
    c.host_only = c.domain == nil
    c.domain = c.domain or host
    -- The prefixes (RFC 6265bis, compared without case): __Host- needs an
    -- explicit Path=/.
    local lower_name = c.name:lower()
    local prefix_host, prefix_secure = lower_name:sub(1, 7) == "__host-", lower_name:sub(1, 9) == "__secure-"
    if (prefix_host or prefix_secure) and not (c.secure and secure_origin) then return false end
    if prefix_host and (not c.host_only or c.path ~= "/") then return false end
    c.path = c.path or default_path(parsed.path)
    local now = os.time()
    if c.max_age then
        c.expires = now + c.max_age
    end
    c.max_age = nil
    c.created = now
    local list = self.list
    -- RFC 6265bis §5.7, "leave Secure cookies alone": an insecure origin
    -- never replaces, deletes or shadows a Secure cookie of the same name
    -- (review: a network attacker's http response fixed an https session).
    if not secure_origin then
        for _, old in ipairs(list) do
            if old.secure and old.name == c.name
                and (domain_match(old.domain, c.domain) or domain_match(c.domain, old.domain))
                and (path_match(c.path, old.path) or path_match(old.path, c.path)) then
                return false
            end
        end
    end
    -- The same name, domain and path replaces (keeping its creation time).
    for i = #list, 1, -1 do
        local old = list[i]
        if old.name == c.name and old.domain == c.domain and old.path == c.path then
            c.created = old.created
            table.remove(list, i)
        end
    end
    if expired(c, now) then
        save(self)
        return true   -- a deletion
    end
    list[#list + 1] = c
    -- Limits per site (its registrable domain: a.evil.com and b.evil.com
    -- share one), then overall; the oldest go first, and a cookie from an
    -- insecure origin never pushes a Secure one out.
    local site = psl.registrable(c.domain) or c.domain
    local function same_site(other)
        return other.site == site
    end
    c.site = site
    local same = 0
    for _, other in ipairs(list) do
        if same_site(other) then same = same + 1 end
    end
    local i = 1
    while same > MAX_PER_DOMAIN and i <= #list do
        if same_site(list[i]) and list[i] ~= c and not (list[i].secure and not secure_origin) then
            table.remove(list, i)
            same = same - 1
        else
            i = i + 1
        end
    end
    if same > MAX_PER_DOMAIN then
        for k = #list, 1, -1 do
            if list[k] == c then table.remove(list, k) break end
        end
        return false
    end
    while #list > MAX_TOTAL do table.remove(list, 1) end
    save(self)
    return true
end

---Stores every Set-Cookie value of one response (the file is written
---once): how many were kept.
---@param u string
---@param headers string[]
---@return integer
function Jar:set_all(u, headers)
    local file, kept = self.file, 0
    self.file = nil
    for _, header in ipairs(headers) do
        if self:set(u, header) then kept = kept + 1 end
    end
    self.file = file
    save(self)
    return kept
end

---The cookies to send to `u`: their list (`{name, value, domain, path,
---expires, secure, http_only}`), longer paths first.
---@param u string
---@return table[]
function Jar:cookies(u)
    local parsed = check_url(u, "cookies")
    local host, now = parsed.hostname:lower(), os.time()
    local found, kept = {}, {}
    for _, c in ipairs(self.list) do
        if not expired(c, now) then
            kept[#kept + 1] = c
            local matches = c.host_only and host == c.domain or (not c.host_only and domain_match(host, c.domain))
            if matches and path_match(parsed.path, c.path) and (not c.secure or parsed.scheme == "https") then
                found[#found + 1] = c
            end
        end
    end
    self.list = kept
    table.sort(found, function(a, b)
        if #a.path ~= #b.path then return #a.path > #b.path end
        return a.created < b.created
    end)
    return found
end

---The Cookie header for `u`, or nil when no cookie applies.
---@param u string
---@return string?
function Jar:header(u)
    local list = self:cookies(u)
    if #list == 0 then return nil end
    local parts = {}
    for i, c in ipairs(list) do parts[i] = c.name .. "=" .. c.value end
    return table.concat(parts, "; ")
end

---Forgets every cookie (and the file's, if the jar has one).
function Jar:clear()
    self.list = {}
    save(self)
end

---A cookie jar, in memory, or kept in `opts.file` (persistent cookies
---only; JSON, written atomically with mode 0600).
---
---```lua
---local j = jar.new({file = "cookies.json"})
---local api = client.new({cookies = j})
---```
---@param opts? {file?: string}
---@return std.http.jar
function M.new(opts)
    opts = options.check(opts, {file = true}, "jar.new")
    local self = setmetatable({list = {}}, Jar)
    if opts.file ~= nil then
        if type(opts.file) ~= "string" then options.bad("jar.new", "file: a path expected") end
        self.file = opts.file
        if fs.exists(opts.file) then
            local text, message, code = fs.read(opts.file)
            if not text then error(("jar.new: %s (%s)"):format(message, code), 2) end
            local list = json.decode(text)
            if type(list) ~= "table" then error("jar.new: " .. opts.file .. " is not a cookie jar", 2) end
            local now = os.time()
            for _, c in ipairs(list) do
                if type(c) == "table" and type(c.name) == "string" and type(c.value) == "string"
                    and type(c.domain) == "string" and type(c.path) == "string" and not expired(c, now) then
                    c.site = psl.registrable(c.domain) or c.domain
                    self.list[#self.list + 1] = c
                end
            end
        end
    end
    return self
end

---Whether `value` is a cookie jar.
---@param value any
---@return boolean
function M.is(value)
    return getmetatable(value) == Jar
end

return M
