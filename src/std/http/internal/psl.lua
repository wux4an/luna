-- @std.http's Public Suffix List (src/std/http/psl.c): the registrable
-- domain of a host, for @std.http.jar. Hosts come as URLs give them (IDN
-- labels in punycode); the list is in UTF-8, so those labels are decoded
-- to compare. Internal.

local core = require("@std.http.native.psl")
local url = require("@std.url")

local M = {}

-- The host's labels in UTF-8 (punycode decoded), lower case.
local function unicode(host)
    local labels = {}
    for label in host:gmatch("[^.]+") do
        if label:sub(1, 4) == "xn--" then
            local decoded = url.punycode_decode(label:sub(5))
            if not decoded then return nil end
            label = decoded
        end
        labels[#labels + 1] = label
    end
    return table.concat(labels, ".")
end

---The registrable domain of `host` (its public suffix and one label more,
---as `host` writes it), or nil when the host is a public suffix itself or
---is malformed.
---@param host string
---@return string?
function M.registrable(host)
    if type(host) ~= "string" or host == "" or host:sub(1, 1) == "." or host:find("..", 1, true) then return nil end
    host = host:lower():gsub("%.$", "")
    local decoded = unicode(host)
    if not decoded then return nil end
    local suffix = core.suffix_labels(decoded)
    local labels = {}
    for label in host:gmatch("[^.]+") do labels[#labels + 1] = label end
    if #labels <= suffix then return nil end
    return table.concat(labels, ".", #labels - suffix)
end

---Whether `domain` is a public suffix (cookies may not be set for it).
---@param domain string
---@return boolean
function M.is_public(domain)
    domain = domain:lower():gsub("%.$", "")
    local decoded = unicode(domain)
    if not decoded then return true end
    local labels = select(2, decoded:gsub("%.", "")) + 1
    return core.suffix_labels(decoded) >= labels
end

return M
