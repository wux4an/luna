-- `exclude` patterns of Luna.toml ([lint], [fmt]; gitignore's,
-- simplified): one with a `/` (leading, as in `/gen.lua`, or inside, as
-- in `src/vendor`) is anchored at the project's root, one without
-- matches any name (`vendor`, `*.gen.lua`); a match covers what is under
-- it. `*` stays within a name, `?` is one character, and a `**` segment
-- is any number of directories (none too).

-- A pattern's segment as a Lua pattern.
local function glob(segment)
  return "^" .. segment:gsub("[%^%$%(%)%%%.%[%]%+%-]", "%%%0"):gsub("%*", "[^/]*"):gsub("%?", "[^/]") .. "$"
end

-- Whether the path's parts from `j` on are under the pattern's parts
-- from `i` on.
local function under(pattern, i, parts, j)
  if i > #pattern then return true end
  if pattern[i] == "**" then
    for k = j, #parts + 1 do
      if under(pattern, i + 1, parts, k) then return true end
    end
    return false
  end
  if j > #parts or not parts[j]:match(glob(pattern[i])) then return false end
  return under(pattern, i + 1, parts, j + 1)
end

-- The parts of a path between its slashes.
local function split(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do parts[#parts + 1] = part end
  return parts
end

---Whether `rel` (a path relative to the project's root) is under one of
---`patterns`.
---@param rel string
---@param patterns? string[]
---@return boolean
return function(rel, patterns)
  local parts = split(rel)
  for _, p in ipairs(patterns or {}) do
    local anchored = p:find("/", 1, true) and p:gsub("/+$", ""):find("/", 1, true)
    local pattern = split(p)
    if #pattern > 0 then
      if anchored then
        if under(pattern, 1, parts, 1) then return true end
      else
        for j = 1, #parts do
          if parts[j]:match(glob(pattern[1])) then return true end
        end
      end
    end
  end
  return false
end
