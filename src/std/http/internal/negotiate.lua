-- @std.http's content negotiation (RFC 9110 §12.5): the client's Accept,
-- Accept-Encoding, Accept-Language and Accept-Charset against what the
-- server offers. Each answers the offer to use, as given, or nil. Ties go
-- to the server's order of offers. Internal.

local mime = require("@std.mime")

local M = {}

-- At most this many ranges of a header are read: a client cannot make
-- negotiation cost more than a constant.
local MAX_RANGES = 64

-- {value, q, params, order} per range, in the header's order.
local function ranges(header)
    local list = {}
    for item in header:gmatch("[^,]+") do
        if #list == MAX_RANGES then break end
        local value, rest = item:match("^[ \t]*([^;%s]+)[ \t]*(.*)$")
        if value then
            local q, params = 1, nil
            for key, val in rest:gmatch(";[ \t]*([^=;%s]+)[ \t]*=[ \t]*([^;%s]*)") do
                key = key:lower()
                if key == "q" then
                    q = val:match("^[01]%.?%d?%d?%d?$") and tonumber(val) or 0
                    if q > 1 then q = 0 end
                else
                    params = params or {}
                    params[key] = val:lower()
                end
            end
            list[#list + 1] = {value = value:lower(), q = q, params = params}
        end
    end
    return list
end

-- The best offer: for each, `match(range, offer)` gives a specificity
-- (or nil); the most specific matching range sets the offer's q.
local function choose(header, offers, key, match)
    if header == nil or header:match("^%s*$") then return offers[1] end
    local list = ranges(header)
    local best, best_q = nil, 0
    for _, offer in ipairs(offers) do
        local k = key(offer)
        local q, specificity = nil, -1
        for _, range in ipairs(list) do
            local s = match(range, k)
            if s and s > specificity then q, specificity = range.q, s end
        end
        if q and q > best_q then best, best_q = offer, q end
    end
    return best
end

local SHORT = {text = "text/plain", html = "text/html", json = "application/json", xml = "application/xml",
               form = "application/x-www-form-urlencoded", multipart = "multipart/form-data",
               event_stream = "text/event-stream"}

---The full media type of an offer: as given with a "/", else a short name
---or an extension (`"json"`, `"csv"`).
---@param offer string
---@return string?
function M.media_type(offer)
    if offer:find("/", 1, true) then return offer:lower() end
    return SHORT[offer] or mime.type(offer)
end

---The offer the Accept header prefers (`{"html", "json"}`), or nil.
---@param header string?
---@param offers string[]
---@return string?
function M.media(header, offers)
    return choose(header, offers, function(offer) return M.media_type(offer) or "" end, function(range, t)
        if range.params then return range.value == t and nil end   -- parameters the offer does not have
        if range.value == t then return 2 end
        local main = range.value:match("^([^/]+)/%*$")
        if main and t:match("^([^/]+)/") == main then return 1 end
        if range.value == "*/*" then return 0 end
        return nil
    end)
end

---The encoding Accept-Encoding prefers among `offers` (`"identity"`
---counts as acceptable unless refused), or nil.
---@param header string?
---@param offers string[]
---@return string?
function M.encoding(header, offers)
    if header ~= nil and not header:match("^%s*$") then
        -- identity is acceptable unless refused: an implicit range of the lowest precedence.
        local refused = false
        for _, range in ipairs(ranges(header)) do
            if (range.value == "identity" or range.value == "*") and range.q == 0 then refused = true end
        end
        if not refused then header = header .. ", identity;q=0.001" end
    end
    return choose(header, offers, string.lower, function(range, e)
        if range.value == e then return 1 end
        if range.value == "*" then return 0 end
        return nil
    end)
end

---The language tag Accept-Language prefers (RFC 4647 basic filtering),
---or nil.
---@param header string?
---@param offers string[]
---@return string?
function M.language(header, offers)
    return choose(header, offers, string.lower, function(range, tag)
        if range.value == "*" then return 0 end
        if tag == range.value then return 2 end
        if tag:sub(1, #range.value + 1) == range.value .. "-" then return 1 end
        return nil
    end)
end

---The charset Accept-Charset prefers, or nil.
---@param header string?
---@param offers string[]
---@return string?
function M.charset(header, offers)
    return choose(header, offers, string.lower, function(range, c)
        if range.value == c then return 1 end
        if range.value == "*" then return 0 end
        return nil
    end)
end

return M
