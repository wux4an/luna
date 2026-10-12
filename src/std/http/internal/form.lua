-- @std.http's urlencoded forms (application/x-www-form-urlencoded, the
-- WHATWG URL Standard's parser through @std.url). Internal.

local url = require("@std.url")

local M = {}

---A form body as a table (a list for a repeated name), or `nil, message,
---"too_long"` past `opts.max_fields` (1000).
---@param body string
---@param opts? {max_fields?: integer}
---@return table<string, string|string[]>?
---@return string?
---@return string?
function M.parse(body, opts)
    local max = opts and opts.max_fields or 1000
    local _, separators = body:gsub("&", "&")
    if separators >= max then
        local count = 0
        for piece in body:gmatch("[^&]+") do
            count = count + 1
            if count > max then return nil, ("more than %d form fields"):format(max), "too_long" end
        end
    end
    return url.query.parse(body)
end

---A table as a form body (names sorted, a list repeats its name).
---@param t table
---@return string
function M.encode(t)
    return url.query.encode(t)
end

return M
