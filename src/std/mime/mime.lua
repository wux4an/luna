-- Maps file names to media types, and parses and formats `Content-Type`
-- headers.
--
-- Lookups never fail: an unknown extension or type gives `nil`. The table
-- is mime-db's, with the choices of mime-types (npm): `mp4` is `video/mp4`
-- and `xml` is `application/xml`. Headers follow
-- [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110#section-8.3).
--
-- # Examples
--
-- ```lua
-- mime.type("photo.JPG") --> "image/jpeg"
-- mime.content_type("style.css") --> "text/css; charset=utf-8"
-- ```
--
-- # Topics
--
-- ## Files and types
-- - [`type`]
-- - [`extension`]
-- - [`extensions`]
-- - [`charset`]
-- - [`content_type`]
-- - [`compressible`]
--
-- ## Headers
-- - [`parse`]
-- - [`format`]
--
-- ## Data
-- - [`db_version`]

-- The table is generated from mime-db into the native core
-- (internals/specs/std-mime.md; src/std/mime/native.c, @std.mime.native).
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

--- Returns the media type of a file name or an extension, or `nil`.
---
--- The case does not matter. Only the text after the last dot of the last
--- path component counts: a name without an extension gives `nil`.
---
--- # Examples
---
--- ```lua
--- mime.type("index.html") --> "text/html"
--- mime.type("JPG") --> "image/jpeg"
--- mime.type("README") --> nil
--- ```
---@param path string a file name, a path or an extension without the dot
---@return string? media_type the media type, in lowercase
function mime.type(path)
  check_string(path, 1, "type")
  local name = path:match("[^/]*$")
  local ext = ("x." .. name):match("%.([^.]*)$")
  if not ext or ext == "" then return nil end
  return core.lookup(ext:lower())
end

--- Returns the preferred extension of a media type, without the dot, or `nil`.
---
--- Parameters and case do not matter: `text/html; charset=utf-8` gives
--- `html`. [`extensions`] lists all of them.
---
--- # Examples
---
--- ```lua
--- mime.extension("application/json") --> "json"
--- mime.extension("TEXT/HTML; charset=utf-8") --> "html"
--- mime.extension("application/x-nothing") --> nil
--- ```
---@param t string a media type, with or without parameters
---@return string? extension the preferred extension, without the dot
function mime.extension(t)
  check_string(t, 1, "extension")
  local exts = core.info(bare(t))
  return exts and exts[1]
end

--- Returns every extension of a media type, the preferred one first, or `nil`.
---
--- Each call returns a new table, so changing it affects no later call.
---
--- # Examples
---
--- ```lua
--- mime.extensions("image/jpeg") --> {"jpg", "jpeg", "jpe"}
--- ```
---@param t string a media type, with or without parameters
---@return string[]? extensions every extension, without dots
function mime.extensions(t)
  check_string(t, 1, "extensions")
  local exts = core.info(bare(t))
  if exts and #exts > 0 then return exts end
  return nil
end

--- Returns the default charset of a media type, or `nil`.
---
--- `UTF-8` for `text/*` types and for the types that mime-db gives one, such
--- as `application/json`. `image/png` has none.
---
--- # Examples
---
--- ```lua
--- mime.charset("application/json") --> "UTF-8"
--- mime.charset("image/png") --> nil
--- ```
---@param t string a media type, with or without parameters
---@return string? charset the default charset, such as `UTF-8`
function mime.charset(t)
  check_string(t, 1, "charset")
  local name = bare(t)
  local _, charset = core.info(name)
  if charset then return charset end
  if name:match("^text/") then return "UTF-8" end
  return nil
end

--- Returns a full `Content-Type` value for a file name or a media type.
---
--- The charset is added when the type has one and the value has none: a
--- value that names a charset keeps it. A file name of an unknown type gives
--- `nil`.
---
--- # Examples
---
--- ```lua
--- mime.content_type("style.css") --> "text/css; charset=utf-8"
--- mime.content_type("image.png") --> "image/png"
--- mime.content_type("text/html; charset=latin1") --> "text/html; charset=latin1"
--- mime.content_type("notes.zzz") --> nil
--- ```
---@param path_or_type string a file name, or a media type (it has a slash)
---@return string? value the `Content-Type` value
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

--- Returns whether compressing a media type helps, or `nil` when unknown.
---
--- The flag is mime-db's: `text/html` is compressible, `image/png` is not.
---
--- # Examples
---
--- ```lua
--- mime.compressible("text/html") --> true
--- mime.compressible("image/png") --> false
--- mime.compressible("x/y") --> nil
--- ```
---@param t string a media type, with or without parameters
---@return boolean? compressible `true` or `false`, or `nil` for an unknown type
function mime.compressible(t)
  check_string(t, 1, "compressible")
  local _, _, compressible = core.info(bare(t))
  return compressible
end

-- RFC 9110 token characters.
local TOKEN = "^[!#$%%&'*+%-.^_`|~%w]+$"

--- A `Content-Type` value split into its type, subtype and parameters.
---@class std.mime.parsed
---@field type string the top-level type, in lowercase: `text`
---@field subtype string the subtype, in lowercase: `plain`
---@field params table<string, string> the parameters by lowercase name, quoted values unquoted

--- Parses a `Content-Type` value into its type, subtype and parameters.
---
--- The type, the subtype and the parameter names come back in lowercase.
--- Quoted values come back unquoted. A repeated parameter is invalid.
---
--- # Examples
---
--- ```lua
--- local t = assert(mime.parse('text/plain; charset="UTF-8"'))
--- print(t.type, t.subtype, t.params.charset) --> text plain UTF-8
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the value is not a `Content-Type`, because a token is bad,
---   a quoted value does not end, or a parameter is given twice.
---
--- ```lua
--- local t, message, code = mime.parse("text/plain; charset")
--- code --> "invalid"
--- ```
---@param value string a `Content-Type` value (RFC 9110)
---@return std.mime.parsed? parsed the type, the subtype and the parameters
---@return string? message why the value is invalid
---@return string? code `invalid`, see Errors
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
  return { type = top:lower(), subtype = sub:lower(), params = params }
end

--- Formats `{type, subtype, params}` as a `Content-Type` value.
---
--- The parameters come out sorted by name. A value that is not a token is
--- quoted, and `"` and `\` inside it are escaped.
---
--- # Examples
---
--- ```lua
--- local t = {type = "text", subtype = "html", params = {charset = "utf-8"}}
--- mime.format(t) --> "text/html; charset=utf-8"
--- t = {type = "multipart", subtype = "form-data", params = {boundary = "a b"}}
--- mime.format(t) --> 'multipart/form-data; boundary="a b"'
--- ```
---
--- # Raises
---
--- Raises if the type, the subtype or a parameter name is not a token.
---@param t {type: string, subtype: string, params?: table<string, string>} the parts of the value
---@return string value the `Content-Type` value
function mime.format(t)
  if type(t) ~= "table" then error("bad argument #1 to 'format' (table expected)", 2) end
  for _, part in ipairs({ t.type, t.subtype }) do
    if type(part) ~= "string" or not part:match(TOKEN) then
      error(("mime.format: %q is not a token"):format(tostring(part)), 2)
    end
  end
  local out = { t.type:lower() .. "/" .. t.subtype:lower() }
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

--- The mime-db version the table was generated from.
---
--- # Examples
---
--- ```lua
--- mime.db_version --> "1.54.0"
--- ```
mime.db_version = core.version

return mime
