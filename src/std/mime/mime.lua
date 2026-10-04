-- @std.mime: media types (docs/specs/std-mime.md). File names to
-- `Content-Type` values and back, from mime-db (generated into the native
-- core, src/std/mime/native.c, @std.mime.native), with the choices of the
-- mime-types package; and RFC 9110 `Content-Type` parsing and formatting.
local core = require("@std.mime.native")

---@class std.mime
local mime = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

-- The bare type of a value: lowercase, without parameters or spaces.
local function bare(t)
    return (t:match("^%s*([^;%s]*)") or ""):lower()
end

--- The media type of a file name or extension (case-insensitive), or
--- `nil`.
---
--- ```lua
--- mime.type("index.html")  --> "text/html"
--- mime.type("JPG")         --> "image/jpeg"
--- ```
---@param path string
---@return string?
function mime.type(path)
    check_string(path, 1, "type")
    local name = path:match("[^/]*$")
    local ext = ("x." .. name):match("%.([^.]*)$")
    if not ext or ext == "" then return nil end
    return core.lookup(ext:lower())
end

--- The preferred extension (without the dot) of a media type, or `nil`.
---
--- ```lua
--- mime.extension("application/json")  --> "json"
--- ```
---@param t string
---@return string?
function mime.extension(t)
    check_string(t, 1, "extension")
    local exts = core.info(bare(t))
    return exts and exts[1]
end

--- Every extension of a media type, the preferred one first, or `nil`.
---
--- ```lua
--- mime.extensions("image/jpeg")  --> {"jpg", "jpeg", "jpe"}
--- ```
---@param t string
---@return string[]?
function mime.extensions(t)
    check_string(t, 1, "extensions")
    local exts = core.info(bare(t))
    if exts and #exts > 0 then return exts end
    return nil
end

--- The default charset of a media type (`"UTF-8"` for `text/*`), or `nil`.
---
--- ```lua
--- mime.charset("application/json")  --> "UTF-8"
--- ```
---@param t string
---@return string?
function mime.charset(t)
    check_string(t, 1, "charset")
    local name = bare(t)
    local _, charset = core.info(name)
    if charset then return charset end
    if name:match("^text/") then return "UTF-8" end
    return nil
end

--- A full `Content-Type` value for a file name or a media type, with the
--- charset when the type has one and the value does not; `nil` for an
--- unknown file type.
---
--- ```lua
--- mime.content_type("style.css")  --> "text/css; charset=utf-8"
--- ```
---@param path_or_type string
---@return string?
function mime.content_type(path_or_type)
    check_string(path_or_type, 1, "content_type")
    local value = path_or_type:find("/", 1, true) and path_or_type or mime.type(path_or_type)
    if not value then return nil end
    if not value:lower():find("charset", 1, true) then
        local charset = mime.charset(value)
        if charset then value = value .. "; charset=" .. charset:lower() end
    end
    return value
end

--- Whether compressing the media type helps (from mime-db), or `nil` when
--- unknown.
---
--- ```lua
--- mime.compressible("text/html")  --> true
--- ```
---@param t string
---@return boolean?
function mime.compressible(t)
    check_string(t, 1, "compressible")
    local _, _, compressible = core.info(bare(t))
    return compressible
end

-- RFC 9110 token characters.
local TOKEN = "^[!#$%%&'*+%-.^_`|~%w]+$"

---@class std.mime.parsed
---@field type string
---@field subtype string
---@field params table<string, string>

--- A `Content-Type` value parsed (RFC 9110): type, subtype and parameter
--- names lowercase, quoted values unquoted; `nil, message, "invalid"` for
--- a malformed value or a repeated parameter.
---
--- ```lua
--- local t = assert(mime.parse('text/plain; charset="UTF-8"'))
--- print(t.type, t.subtype, t.params.charset)  --> text plain UTF-8
--- ```
---@param value string
---@return std.mime.parsed? parsed
---@return string? message
---@return string? code
function mime.parse(value)
    check_string(value, 1, "parse")
    local function fail(what)
        return nil, ("mime.parse: %s: %q"):format(what, value), "invalid"
    end
    local top, sub, rest = value:match("^[ \t]*([^/;%s]+)/([^;%s]+)[ \t]*(.*)$")
    if not top or not top:match(TOKEN) or not sub:match(TOKEN) then return fail("not a media type") end
    local params, i = {}, 1
    while i <= #rest do
        local spaces = rest:match("^[ \t]*;[ \t]*", i)
        if not spaces then return fail("expected ';'") end
        i = i + #spaces
        if i <= #rest and rest:sub(i, i) ~= ";" then
            local name = rest:match("^([^=;%s]+)=", i)
            if not name or not name:match(TOKEN) then return fail("bad parameter") end
            i = i + #name + 1
            local v
            if rest:sub(i, i) == '"' then
                local out, j = {}, i + 1
                while true do
                    local c = rest:sub(j, j)
                    if c == "" then return fail("unterminated quoted string") end
                    if c == '"' then break end
                    if c == "\\" then
                        j = j + 1
                        c = rest:sub(j, j)
                        if c == "" then return fail("unterminated quoted string") end
                    end
                    out[#out + 1] = c
                    j = j + 1
                end
                v, i = table.concat(out), j + 1
            else
                v = rest:match("^[^;%s]*", i)
                if v == "" or not v:match(TOKEN) then return fail("bad parameter value") end
                i = i + #v
            end
            name = name:lower()
            if params[name] ~= nil then return fail("repeated parameter " .. name) end
            params[name] = v
            local after = rest:match("^[ \t]*", i)
            i = i + #after
        end
    end
    return {type = top:lower(), subtype = sub:lower(), params = params}
end

--- A `Content-Type` value from `{type, subtype, params}`: parameters sorted,
--- values quoted when they are not tokens. Names that are not tokens raise.
---
--- ```lua
--- mime.format({type = "text", subtype = "html", params = {charset = "utf-8"}})
--- --> "text/html; charset=utf-8"
--- ```
---@param t {type: string, subtype: string, params?: table<string, string>}
---@return string
function mime.format(t)
    if type(t) ~= "table" then error("bad argument #1 to 'format' (table expected)", 2) end
    for _, part in ipairs({t.type, t.subtype}) do
        if type(part) ~= "string" or not part:match(TOKEN) then
            error(("mime.format: %q is not a token"):format(tostring(part)), 2)
        end
    end
    local out = {t.type:lower() .. "/" .. t.subtype:lower()}
    local names = {}
    for name in pairs(t.params or {}) do
        if type(name) ~= "string" or not name:match(TOKEN) then
            error(("mime.format: parameter %q is not a token"):format(tostring(name)), 2)
        end
        names[#names + 1] = name
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local v = tostring(t.params[name])
        if not v:match(TOKEN) then v = '"' .. v:gsub('[\\"]', "\\%0") .. '"' end
        out[#out + 1] = name:lower() .. "=" .. v
    end
    return table.concat(out, "; ")
end

--- The mime-db version of the table.
mime.db_version = core.version

return mime
