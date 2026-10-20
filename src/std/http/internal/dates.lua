-- @std.http's dates (RFC 9110 §5.6.7): IMF-fixdate written, and the two
-- obsolete forms a recipient must accept read too. Times are Unix seconds.
-- Internal.

local M = {}

local DAYS = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"}
local LONG_DAYS = {Sunday = true, Monday = true, Tuesday = true, Wednesday = true, Thursday = true, Friday = true,
                   Saturday = true}
local MONTHS = {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}
local MONTH = {}
for i, name in ipairs(MONTHS) do MONTH[name] = i end
local SHORT_DAY = {}
for _, name in ipairs(DAYS) do SHORT_DAY[name] = true end

-- Days since 1970-01-01 of a civil date (Howard Hinnant's algorithm).
local function days_from_civil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

local function civil_from_days(z)
    z = z + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local d = doy - math.floor((153 * mp + 2) / 5) + 1
    local m = mp < 10 and mp + 3 or mp - 9
    return yoe + era * 400 + (m <= 2 and 1 or 0), m, d
end

local function days_in(y, m)
    if m == 2 then return (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or 28 end
    return ({31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31})[m]
end

---`time` (Unix seconds) as an IMF-fixdate: `"Sun, 06 Nov 1994 08:49:37 GMT"`.
---@param time number
---@return string
function M.format(time)
    time = math.floor(time)
    local days = math.floor(time / 86400)
    local seconds = time - days * 86400
    local y, m, d = civil_from_days(days)
    return ("%s, %02d %s %04d %02d:%02d:%02d GMT"):format(DAYS[(days + 4) % 7 + 1], d, MONTHS[m], y,
                                                         math.floor(seconds / 3600), math.floor(seconds % 3600 / 60),
                                                         seconds % 60)
end

local function build(y, month, d, hh, mm, ss)
    local m = MONTH[month]
    y, d, hh, mm, ss = tonumber(y), tonumber(d), tonumber(hh), tonumber(mm), tonumber(ss)
    if not m or d < 1 or d > days_in(y, m) or hh > 23 or mm > 59 or ss > 60 then return nil end
    return days_from_civil(y, m, d) * 86400 + hh * 3600 + mm * 60 + math.min(ss --[[@as number]], 59)
end

---Unix seconds of an HTTP date in any of its three forms, or `nil`.
---@param text string
---@return integer?
function M.parse(text)
    if type(text) ~= "string" or #text > 64 then return nil end
    local wd, d, mon, y, hh, mm, ss = text:match("^(%a%a%a), (%d%d) (%a%a%a) (%d%d%d%d) (%d%d):(%d%d):(%d%d) GMT$")
    if wd then
        if not SHORT_DAY[wd] then return nil end
        return build(y, mon, d, hh, mm, ss)
    end
    wd, d, mon, y, hh, mm, ss = text:match("^(%a+), (%d%d)%-(%a%a%a)%-(%d%d) (%d%d):(%d%d):(%d%d) GMT$")
    if wd then
        if not LONG_DAYS[wd] then return nil end
        y = tonumber(y)
        return build(y < 70 and 2000 + y or 1900 + y, mon, d, hh, mm, ss)
    end
    wd, mon, d, hh, mm, ss, y = text:match("^(%a%a%a) (%a%a%a) ([ %d]%d) (%d%d):(%d%d):(%d%d) (%d%d%d%d)$")
    if wd then
        if not SHORT_DAY[wd] then return nil end
        return build(y, mon, d:gsub(" ", ""), hh, mm, ss)
    end
    return nil
end

return M
