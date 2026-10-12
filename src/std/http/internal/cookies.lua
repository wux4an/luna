-- @std.http's cookies (RFC 6265 and its revision, RFC 6265bis): the
-- Cookie header read, Set-Cookie written with its rules (prefixes,
-- SameSite=None and Partitioned only with Secure) and read for a jar.
-- Internal.

local dates = require("@std.http.internal.dates")

local M = {}

local function bad(message)
    error(("bad argument to 'set_cookie' (%s)"):format(message), 4)
end

local TOKEN = "^[!#$%%&'*+%-.^_`|~%w]+$"
-- An attribute's value: no control characters and no semicolon.
local ATTRIBUTE = "^[^%c;]*$"

local function trim(s)
    return (s:gsub("^[ \t]+", ""):gsub("[ \t]+$", ""))
end

---The cookies of a Cookie header: `{name = value}`, the first of a
---repeated name, surrounding quotes dropped.
---@param header string
---@return table<string, string>
function M.parse(header)
    local cookies = {}
    for pair in header:gmatch("[^;]+") do
        local name, value = pair:match("^([^=]*)=(.*)$")
        if name then
            name, value = trim(name), trim(value)
            if name ~= "" and cookies[name] == nil then
                cookies[name] = value:match('^"(.*)"$') or value
            end
        end
    end
    return cookies
end

local SAME_SITE = {strict = "Strict", lax = "Lax", none = "None"}
local OPTIONS = {path = true, domain = true, expires = true, max_age = true, secure = true, http_only = true,
                 same_site = true, partitioned = true}

---A Set-Cookie value. Raises for what a browser would refuse or what
---could inject attributes.
---@param name string
---@param value string
---@param opts? {path?: string, domain?: string, expires?: number, max_age?: integer, secure?: boolean, http_only?: boolean, same_site?: "strict"|"lax"|"none", partitioned?: boolean}
---@return string
function M.format(name, value, opts)
    if type(name) ~= "string" or not name:match(TOKEN) then bad(("name %q is not a token"):format(tostring(name))) end
    -- cookie-octet: printable ASCII without space, DQUOTE, comma, semicolon, backslash.
    if type(value) ~= "string" or value:find("[^\33-\126]") or value:find('[",;\\]') then
        bad("value: cookie characters expected (no space, quote, comma, semicolon or backslash: encode it)")
    end
    opts = opts or {}
    if type(opts) ~= "table" then bad("options: a table expected") end
    for key in pairs(opts) do
        if not OPTIONS[key] then bad(("unknown option '%s'"):format(tostring(key))) end
    end
    local parts = {name .. "=" .. value}
    if opts.path ~= nil then
        if type(opts.path) ~= "string" or not opts.path:match(ATTRIBUTE) then bad("path: no control characters or ';'") end
        parts[#parts + 1] = "Path=" .. opts.path
    end
    if opts.domain ~= nil then
        if type(opts.domain) ~= "string" or not opts.domain:match("^%.?[%w%-]+[%w%-%.]*$") then bad("domain: a host name expected") end
        parts[#parts + 1] = "Domain=" .. opts.domain
    end
    if opts.expires ~= nil then
        if type(opts.expires) ~= "number" then bad("expires: a time (Unix seconds) expected") end
        parts[#parts + 1] = "Expires=" .. dates.format(opts.expires)
    end
    if opts.max_age ~= nil then
        if type(opts.max_age) ~= "number" or opts.max_age % 1 ~= 0 then bad("max_age: whole seconds expected") end
        parts[#parts + 1] = "Max-Age=" .. ("%d"):format(opts.max_age)
    end
    if opts.secure then parts[#parts + 1] = "Secure" end
    if opts.http_only then parts[#parts + 1] = "HttpOnly" end
    if opts.same_site ~= nil then
        local same_site = SAME_SITE[opts.same_site]
        if not same_site then bad("same_site: \"strict\", \"lax\" or \"none\" expected") end
        if same_site == "None" and not opts.secure then bad("same_site = \"none\" needs secure = true") end
        parts[#parts + 1] = "SameSite=" .. same_site
    end
    if opts.partitioned then
        if not opts.secure then bad("partitioned needs secure = true") end
        parts[#parts + 1] = "Partitioned"
    end
    local lower = name:lower()
    if lower:sub(1, 7) == "__host-" and (not opts.secure or opts.path ~= "/" or opts.domain ~= nil) then
        bad("a __Host- cookie needs secure = true, path = \"/\" and no domain")
    elseif lower:sub(1, 9) == "__secure-" and not opts.secure then
        bad("a __Secure- cookie needs secure = true")
    end
    return table.concat(parts, "; ")
end

---A Set-Cookie header read for a jar: `{name, value, path, domain,
---expires, max_age, secure, http_only, same_site, partitioned}`, or `nil`
---when it has no name. Unknown attributes are ignored, as browsers do.
---@param header string
---@return table?
function M.parse_set(header)
    local first, rest = header:match("^([^;]*)(.*)$")
    local name, value = first:match("^([^=]*)=(.*)$")
    if not name then return nil end
    name, value = trim(name), trim(value)
    if name == "" then return nil end
    local cookie = {name = name, value = value}
    for attribute in rest:gmatch(";([^;]*)") do
        local key, val = attribute:match("^([^=]*)=?(.*)$")
        key, val = trim(key):lower(), trim(val)
        -- RFC 6265bis: an attribute value over 1024 bytes is ignored.
        if #val > 1024 then key = "" end
        if key == "expires" then
            cookie.expires = dates.parse(val)
        elseif key == "max-age" then
            cookie.max_age = val:match("^%-?%d+$") and tonumber(val) or nil
        elseif key == "domain" and val ~= "" then
            cookie.domain = val:gsub("^%.", ""):lower()
        elseif key == "path" and val:sub(1, 1) == "/" then
            cookie.path = val
        elseif key == "secure" then
            cookie.secure = true
        elseif key == "httponly" then
            cookie.http_only = true
        elseif key == "samesite" then
            cookie.same_site = SAME_SITE[val:lower()] and val:lower() or nil
        elseif key == "partitioned" then
            cookie.partitioned = true
        end
    end
    return cookie
end

return M
