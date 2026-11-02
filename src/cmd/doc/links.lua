-- Other sites' names (internals/specs/luna-doc.md, intersphinx's way): every
-- luna doc site writes `_luna/links.js`, its inventory (each public name
-- and its page), and `[doc] links = { key = "url" }` links the names
-- whose first part is `key` (`` [`penlight.List`] ``) to that site. luna
-- fetches nothing: a `file://` URL's inventory is read, so the page and
-- the name are checked; for any other URL a name goes to the site's root.
local fs = require("@std.fs")

local links = {}

---The inventory of a site as JavaScript: `{[name] = page}` (a page from
---the site's root, with its anchor), loaded by a `<script>` as well as
---read by luna.
---@param names table<string, string>
---@return string
function links.inventory_js(names)
  local json = require("@std.json")
  local keys = {}
  for name in pairs(names) do keys[#keys + 1] = name end
  table.sort(keys)
  local parts = {}
  for i, name in ipairs(keys) do parts[i] = json.encode(name) .. ":" .. json.encode(names[name]) end
  return "window.lunaLinks = {\n" .. table.concat(parts, ",\n") .. "\n};\n"
end

---The names of an inventory (links.inventory_js's text), or nil.
---@param text string
---@return table<string, string>?
function links.parse(text)
  local body = text and text:match("^window%.lunaLinks = (%b{});%s*$")
  local ok, value = pcall(require("@std.json").decode, body or "")
  if not ok or type(value) ~= "table" then return nil end
  -- Only names with a page that is text: anything else is left out.
  local names = {}
  for name, page in pairs(value) do
    if type(name) == "string" and type(page) == "string" then names[name] = page end
  end
  return names
end

---A resolver of `[doc] links` (`{key = url}`): for a name whose first
---part is a key, its link (nil when it names nothing of that site's
---inventory) and whether the key is one of the links at all.
---@param config table<string, string>?
---@return fun(name: string): string?, boolean
function links.resolver(config)
  local inventories = {}
  config = config or {}
  local function inventory(key)
    if inventories[key] == nil then
      local url = config[key]
      local path = url:match("^file://(.*)$")
      local found = path and links.parse(fs.read((path:gsub("/$", "")) .. "/_luna/links.js") or "")
      inventories[key] = found or false
    end
    return inventories[key]
  end
  return function(name)
    local key, rest = name:match("^([%w_-]+)[.:](.+)$")
    local url = key and config[key]
    if not url then
      url = config[name]
      if url then return url, true end
      return nil, false
    end
    -- (In Lua 5.1 "/?$" matches twice: the slashes go, then one comes back.)
    local base = url:gsub("/*$", "") .. "/"
    local names = inventory(key)
    if not names then return base, true end
    local page = names[rest] or names[name]
    return page and base .. page or nil, true
  end
end

return links
