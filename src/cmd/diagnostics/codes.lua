-- The registry of every error, warning and lint luna reports
-- (internals/specs/luna-lint.md): one entry per code in
-- src/cmd/diagnostics/codes/<range>.lua. A code never changes meaning and
-- is never reused. E: an error (luna stops), W: a warning luna gives on its
-- own, L: a lint (its level comes from its group and the configuration).
-- An entry with `retired` (the reason) is a code no longer given: it stays,
-- explained, and is never reused; lint levels and --list leave it out.

local codes = {}

-- The range files, in order.
local RANGES = { "e01", "e02", "e03", "e04", "e06", "e07", "e08", "e09", "e10", "e11", "e12", "e13", "e14", "e15", "l1",
  "l2",
  "l3",
  "l7",
  "l8" }

-- Lint groups and their default level (Clippy's).
codes.GROUPS = {
  correctness = "deny",
  suspicious = "warn",
  style = "warn",
  complexity = "warn",
  perf = "warn",
  pedantic = "allow",
  annotations = "warn",
  doc = "warn",
}

local KINDS = { E = "error", W = "warning", L = "lint" }

local list, by_key = {}, {}
for _, range in ipairs(RANGES) do
  for _, entry in ipairs(require("luna.cmd.diagnostics.codes." .. range)) do
    entry.kind = KINDS[entry.code:sub(1, 1)]
    if entry.kind == "lint" and not entry.level then entry.level = codes.GROUPS[entry.group] end
    list[#list + 1] = entry
    by_key[entry.code:lower()] = entry
    by_key[entry.name] = entry
  end
end
table.sort(list, function(a, b) return a.code < b.code end)

---Every entry, sorted by code.
---@return table[]
function codes.all()
  return list
end

---The entry of a code (any case) or a name; nil when there is none.
---@param key string
---@return table?
function codes.get(key)
  return by_key[tostring(key):lower()]
end

---The closest code or name to a key no entry has, or nil.
---@param key string
---@return string?
function codes.suggest(key)
  local text = require("@std.text")
  local best, best_distance = nil, 3
  for _, entry in ipairs(list) do
    for _, candidate in ipairs({ entry.code, entry.name }) do
      local distance = text.levenshtein(key:lower(), candidate:lower())
      if distance and distance < best_distance then best, best_distance = candidate, distance end
    end
  end
  return best
end

return codes
