-- Parses, compares and matches versions with Semantic Versioning 2.0.0 and
-- npm's range language.
--
-- A version is a string such as "1.4.0-beta.2+build.7", or a version that
-- [`parse`] returns. Every function that takes a version takes either. A
-- malformed version or range is not a raised error: the function returns
-- `nil, message, code` with the code `invalid`. A wrong argument type raises.
--
-- Ranges follow npm (node-semver): comparators, `||`, `x` ranges, `~`, `^` and
-- hyphen ranges. A prerelease matches only through a comparator of the same
-- `major.minor.patch` that has a prerelease, unless `include_prerelease` is set.
--
-- # Examples
--
-- ```lua
-- local v = assert(semver.parse("1.4.0-beta.2+build.7"))
-- v.major --> 1
-- semver.compare("1.0.0-alpha", "1.0.0") --> -1
-- semver.satisfies("1.4.2", "^1.2.0") --> true
-- semver.max_satisfying({"1.2.0", "1.9.3", "2.0.0"}, "~1.2 || ^1.9") --> "1.9.3"
-- semver.increment("1.4.2", "minor") --> "1.5.0"
-- ```
--
-- # Topics
--
-- ## Parsing and comparing
-- - [`parse`]
-- - [`valid`]
-- - [`compare`]
-- - [`sort`]
--
-- ## Ranges
-- - [`range`]
-- - [`satisfies`]
-- - [`max_satisfying`]
-- - [`min_satisfying`]
--
-- ## Changing versions
-- - [`increment`]

-- (Developer notes: a Lua module, no native core. Ranges compile to sets of
-- primitive comparators as node-semver does; internals/specs/std-semver.md.)

--- A namespace of versions and ranges: the functions of this module.
---
--- # Examples
---
--- ```lua
--- semver.compare("2.0.0", "1.9.9") --> 1
--- ```
---@class std.semver
local semver = {}

--- A parsed version: its numbers, prerelease and build identifiers.
---
--- Compare two versions with `==`, `<` and `<=`: they follow SemVer's
--- precedence, and build metadata does not count.
---
--- # Examples
---
--- ```lua
--- local v = semver.parse("2.0.0-rc.1")
--- v.prerelease[1] --> "rc"
--- v < semver.parse("2.0.0") --> true
--- ```
---@class std.semver.version
---@field major integer the major number
---@field minor integer the minor number
---@field patch integer the patch number
---@field prerelease (string|integer)[] the prerelease identifiers; numeric ones are numbers
---@field build string[] the build identifiers, as strings
local Version = {}
Version.__index = Version

local MAX = 9007199254740991 -- 2^53 - 1

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function invalid(func, what, s)
  return nil, ("semver.%s: %s: %q"):format(func, what, s), "invalid"
end

-- A numeric identifier: digits without a leading zero, at most 2^53 - 1.
local function number(s)
  if not s:match("^%d+$") or (#s > 1 and s:sub(1, 1) == "0") then return nil end
  local n = tonumber(s)
  if n > MAX then return nil end
  return n
end

-- Dot-separated identifiers of a prerelease (numbers kept as numbers) or
-- a build (strings), or nil.
local function identifiers(s, prerelease)
  local list = {}
  for part in (s .. "."):gmatch("([^.]*)%.") do
    if part == "" or part:find("[^%w%-]") then return nil end
    if prerelease and part:match("^%d+$") then
      local n = number(part)
      if not n then return nil end
      list[#list + 1] = n
    else
      list[#list + 1] = part
    end
  end
  return list
end

local function make(major, minor, patch, prerelease, build)
  return setmetatable({
    major = major,
    minor = minor,
    patch = patch,
    prerelease = prerelease or {},
    build = build or {},
  }, Version)
end

-- Parses a strict version; nil when it is not one.
local function parse_strict(s)
  local core, rest = s:match("^(%d+%.%d+%.%d+)(.*)$")
  if not core then return nil end
  local ma, mi, pa = core:match("^(%d+)%.(%d+)%.(%d+)$")
  local major, minor, patch = number(ma), number(mi), number(pa)
  if not (major and minor and patch) then return nil end
  local pre, build = {}, {}
  local pre_text, build_text = rest:match("^%-([^+]*)(.*)$")
  if pre_text then
    pre = identifiers(pre_text, true)
    if not pre then return nil end
    rest = build_text
  end
  if rest ~= "" then
    local b = rest:match("^%+(.*)$")
    build = b and identifiers(b, false)
    if not build then return nil end
  end
  return make(major, minor, patch, pre, build)
end

--- The options of [`parse`].
---@class std.semver.parse_options
---@field loose? boolean accepts spaces and a leading `v` or `=`; default `false`

--- Parses `s` as a semantic version.
---
--- With `opts.loose`, spaces around the version and a leading `v` or `=` are
--- accepted. A strict version has no `v` prefix.
---
--- # Examples
---
--- ```lua
--- local v = assert(semver.parse("1.4.0-beta.2+build.7"))
--- v.major --> 1
--- v.prerelease[1] --> "beta"
--- v.build[1] --> "build"
--- tostring(v) --> "1.4.0-beta.2+build.7"
--- ```
---
--- With `loose`, a `v` prefix is accepted:
---
--- ```lua
--- semver.parse("v1.2.3", { loose = true }).patch --> 3
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: `s` is not a semantic version.
---
--- ```lua
--- local v, message, code = semver.parse("1.2")
--- code --> "invalid"
--- message --> 'semver.parse: not a semantic version: "1.2"'
--- ```
---@param s string the version text
---@param opts? std.semver.parse_options
---@return std.semver.version? version the parsed version, or `nil`
---@return string? message why `s` is not a version
---@return string? code a stable code (see Errors)
function semver.parse(s, opts)
  check_string(s, 1, "parse")
  local text = s
  if opts and opts.loose then
    text = text:match("^%s*(.-)%s*$"):gsub("^[=v]+%s*", "")
  end
  local v = parse_strict(text)
  if not v then return invalid("parse", "not a semantic version", s) end
  return v
end

--- Returns `true` if `s` is a strict semantic version.
---
--- # Examples
---
--- ```lua
--- semver.valid("1.2.3") --> true
--- semver.valid("v1.2.3") --> false
--- semver.valid("1.2") --> false
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- semver.valid(123)
--- ```
---@param s string the version text
---@return boolean
function semver.valid(s)
  check_string(s, 1, "valid")
  return parse_strict(s) ~= nil
end

local function coerce(v, n, func)
  if getmetatable(v) == Version then return v end
  check_string(v, n, func)
  return parse_strict(v)
end

local function compare_identifiers(a, b)
  local na, nb = type(a) == "number", type(b) == "number"
  if na and nb then return a < b and -1 or (a > b and 1 or 0) end
  if na then return -1 end
  if nb then return 1 end
  return a < b and -1 or (a > b and 1 or 0)
end

local function compare(a, b)
  for _, part in ipairs({ "major", "minor", "patch" }) do
    if a[part] ~= b[part] then return a[part] < b[part] and -1 or 1 end
  end
  local pa, pb = a.prerelease, b.prerelease
  if #pa == 0 and #pb == 0 then return 0 end
  if #pa == 0 then return 1 end
  if #pb == 0 then return -1 end
  for i = 1, math.max(#pa, #pb) do
    if pa[i] == nil then return -1 end
    if pb[i] == nil then return 1 end
    local c = compare_identifiers(pa[i], pb[i])
    if c ~= 0 then return c end
  end
  return 0
end

--- The version as text, such as `1.4.0-beta.2+build.7`.
---
--- # Examples
---
--- ```lua
--- tostring(semver.parse("1.4.0-beta.2+build.7")) --> "1.4.0-beta.2+build.7"
--- ```
---@return string
function Version:__tostring()
  local s = ("%d.%d.%d"):format(self.major, self.minor, self.patch)
  if #self.prerelease > 0 then
    local parts = {}
    for i, id in ipairs(self.prerelease) do parts[i] = tostring(id) end
    s = s .. "-" .. table.concat(parts, ".")
  end
  if #self.build > 0 then s = s .. "+" .. table.concat(self.build, ".") end
  return s
end

--- Whether two versions have the same precedence (build metadata is ignored).
---
--- # Examples
---
--- ```lua
--- semver.parse("1.0.0+a") == semver.parse("1.0.0+b") --> true
--- ```
function Version.__eq(a, b) return compare(a, b) == 0 end

--- Whether the first version has lower precedence than the second.
---
--- # Examples
---
--- ```lua
--- semver.parse("1.0.0-rc.1") < semver.parse("1.0.0") --> true
--- ```
function Version.__lt(a, b) return compare(a, b) < 0 end

--- Whether the first version has lower or equal precedence than the second.
---
--- # Examples
---
--- ```lua
--- semver.parse("1.0.0") <= semver.parse("1.0.0+b") --> true
--- ```
function Version.__le(a, b) return compare(a, b) <= 0 end

--- Compares two versions by precedence: -1, 0 or 1.
---
--- Build metadata is ignored: `1.0.0+a` and `1.0.0+b` compare equal.
---
--- # Examples
---
--- ```lua
--- semver.compare("1.0.0-alpha", "1.0.0") --> -1
--- semver.compare("1.0.0+a", "1.0.0+b") --> 0
--- ```
---
--- # Raises
---
--- Raises if a version is malformed.
---
--- ```lua should-raise
--- semver.compare("1.2", "1.0.0")
--- ```
---@param a string|std.semver.version the first version
---@param b string|std.semver.version the second version
---@return integer order -1, 0 or 1 as `a` is lower, equal or higher than `b`
function semver.compare(a, b)
  local va, vb = coerce(a, 1, "compare"), coerce(b, 2, "compare")
  if not va or not vb then
    error(("semver.compare: not a semantic version: %q"):format(tostring(va and b or a)), 2)
  end
  return compare(va, vb)
end

--- The options of [`sort`].
---@class std.semver.sort_options
---@field descending? boolean highest first; default `false`

--- Returns a sorted copy of `list`, lowest version first.
---
--- `list` itself does not change. With `opts.descending`, the highest version
--- comes first.
---
--- # Examples
---
--- ```lua
--- semver.sort({"1.10.0", "1.2.0", "1.2.0-rc.1"}) --> {"1.2.0-rc.1", "1.2.0", "1.10.0"}
--- semver.sort({"1.10.0", "1.2.0"}, { descending = true })[1] --> "1.10.0"
--- ```
---
--- # Raises
---
--- Raises if a version of `list` is malformed.
---
--- ```lua should-raise
--- semver.sort({"1.0.0", "x"})
--- ```
---@param list (string|std.semver.version)[] the versions to sort
---@param opts? std.semver.sort_options
---@return (string|std.semver.version)[] sorted the same versions, in a list of their own
function semver.sort(list, opts)
  local copy = {}
  for i, v in ipairs(list) do copy[i] = v end
  local descending = opts and opts.descending
  table.sort(copy, function(a, b)
    local c = semver.compare(a, b)
    if descending then return c > 0 end
    return c < 0
  end)
  return copy
end

-- --- increments ---------------------------------------------------------------

local function bump_pre(v, identifier)
  local pre = v.prerelease
  if #pre == 0 then
    v.prerelease = { 0 }
  else
    local i = #pre
    while i >= 1 and type(pre[i]) ~= "number" do i = i - 1 end
    if i >= 1 then pre[i] = pre[i] + 1 else pre[#pre + 1] = 0 end
  end
  if identifier then
    -- Keep the bumped number when the prerelease already starts with
    -- the identifier's parts followed by a number; else start the
    -- identifier at 0 (1.2.0-beta.1 → beta.2; 1.2.0-alpha.3 → beta.0).
    local parts = identifiers(identifier, true) --[[@as table]]
    local same = true
    for i, part in ipairs(parts) do
      if v.prerelease[i] == nil or compare_identifiers(v.prerelease[i], part) ~= 0 then same = false end
    end
    if not same or type(v.prerelease[#parts + 1]) ~= "number" then
      parts[#parts + 1] = 0
      v.prerelease = parts
    end
  end
end

--- Returns the next version of `v`, bumped at `part`.
---
--- `part` is `"major"`, `"minor"`, `"patch"`, `"premajor"`, `"preminor"`,
--- `"prepatch"` or `"prerelease"`; the last three take an optional prerelease
--- `identifier`. `"release"` drops the prerelease.
---
--- # Examples
---
--- ```lua
--- semver.increment("1.4.2", "minor") --> "1.5.0"
--- semver.increment("1.4.2", "prerelease", "rc") --> "1.4.3-rc.0"
--- semver.increment("1.4.3-rc.0", "release") --> "1.4.3"
--- ```
---
--- An identifier keeps its number when the prerelease already has it:
---
--- ```lua
--- semver.increment("1.2.0-beta.1", "prerelease", "beta") --> "1.2.0-beta.2"
--- semver.increment("1.2.0-alpha.3", "prerelease", "beta") --> "1.2.0-beta.0"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: `v` is not a version, or `"release"` is used on a version without a
---  prerelease.
---
--- ```lua
--- local version, message, code = semver.increment("1.4", "minor")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `part` is not one of the parts above, or `identifier` is not a valid
--- prerelease identifier.
---
--- ```lua should-raise
--- semver.increment("1.4.2", "huge")
--- ```
---@param v string|std.semver.version the version to bump
---@param part string the part to bump
---@param identifier? string the prerelease identifier, such as `"rc"`
---@return string? version the bumped version
---@return string? message why `v` cannot be bumped
---@return string? code a stable code (see Errors)
function semver.increment(v, part, identifier)
  local base = coerce(v, 1, "increment")
  if not base then return invalid("increment", "not a semantic version", tostring(v)) end
  if identifier ~= nil and (type(identifier) ~= "string" or not identifiers(identifier, true)) then
    error(("semver.increment: invalid prerelease identifier %q"):format(tostring(identifier)), 2)
  end
  local r = make(base.major, base.minor, base.patch, { unpack(base.prerelease) })
  local has_pre = #r.prerelease > 0
  if part == "major" then
    if r.minor ~= 0 or r.patch ~= 0 or not has_pre then r.major = r.major + 1 end
    r.minor, r.patch, r.prerelease = 0, 0, {}
  elseif part == "minor" then
    if r.patch ~= 0 or not has_pre then r.minor = r.minor + 1 end
    r.patch, r.prerelease = 0, {}
  elseif part == "patch" then
    if not has_pre then r.patch = r.patch + 1 end
    r.prerelease = {}
  elseif part == "premajor" then
    r.major, r.minor, r.patch, r.prerelease = r.major + 1, 0, 0, {}
    bump_pre(r, identifier)
  elseif part == "preminor" then
    r.minor, r.patch, r.prerelease = r.minor + 1, 0, {}
    bump_pre(r, identifier)
  elseif part == "prepatch" then
    r.patch, r.prerelease = r.patch + 1, {}
    bump_pre(r, identifier)
  elseif part == "prerelease" then
    if not has_pre then r.patch = r.patch + 1 end
    bump_pre(r, identifier)
  elseif part == "release" then
    if not has_pre then return invalid("increment", "not a prerelease", tostring(v)) end
    r.prerelease = {}
  else
    error(("semver.increment: unknown part %q"):format(tostring(part)), 2)
  end
  return tostring(r)
end

-- --- ranges -------------------------------------------------------------------

--- A parsed range, made by [`range`]: test versions with its `test` method.
---
--- # Examples
---
--- ```lua
--- local r = semver.range(">=1.0.0 <2.0.0")
--- r:test("1.5.0") --> true
--- ```
---@class std.semver.range
---@field private sets table[]
---@field private include_pre boolean
---@field private text string
local Range = {}
Range.__index = Range

local function is_x(part) return part == nil or part == "" or part == "x" or part == "X" or part == "*" end

-- A partial version: M, M.m, M.m.p with x/X/* wildcards, an optional
-- prerelease and build. Returns the parts (strings), or nil.
local function partial(s)
  s = s:gsub("^v", "")
  local main, pre = s:match("^([^-+]*)%-?([^+]*)")
  if not main then return nil end
  local parts = {}
  for p in (main .. "."):gmatch("([^.]*)%.") do parts[#parts + 1] = p end
  if #parts > 3 or parts[1] == "" then return nil end
  for i = 1, 3 do
    local p = parts[i]
    if p ~= nil and not is_x(p) and not number(p) then return nil end
    -- After a wildcard, the rest must be wildcards too.
    if i > 1 and is_x(parts[i - 1]) and not is_x(p) then return nil end
  end
  local build = s:match("%+(.*)$")
  if build and not identifiers(build, false) then return nil end
  if pre ~= "" then
    if is_x(parts[3]) or not identifiers(pre, true) then return nil end
  else
    pre = nil
  end
  return parts[1], parts[2], parts[3], pre
end

-- Primitive comparators as {op, version}; op "" matches any version.
local ANY = { op = "", any = true }
local NOTHING = { op = "<", version = make(0, 0, 0, { 0 }) }

local function comparator(op, text)
  local v = parse_strict(text)
  return v and { op = op, version = v }
end

local function text_of(M, m, p, pre)
  return ("%d.%d.%d%s"):format(M, m, p, pre and ("-" .. pre) or "")
end

-- Desugars one comparator token (for example "^1.2", ">=1.x", "~1") into
-- primitive comparators appended to `out`; false when malformed.
local function desugar(token, out, include_pre)
  local op, rest = token:match("^([<>=~^]*)(.*)$")
  if op == "~>" then op = "~" end
  if not ({ [""] = true, ["="] = true, ["<"] = true, [">"] = true, ["<="] = true, [">="] = true,
      ["~"] = true, ["^"] = true })[op] then
    return false
  end
  if rest == "" then return false end
  local M, m, p, pre = partial(rest)
  if not M then return false end
  local lower_pre = include_pre and "0" or nil
  local nM, nm, np = tonumber(M), tonumber(m), tonumber(p)
  local function add(o, text) out[#out + 1] = assert(comparator(o, text)) end
  if op == "~" then
    if is_x(M) then
      out[#out + 1] = ANY
    elseif is_x(m) then
      add(">=", text_of(nM, 0, 0, lower_pre)); add("<", text_of(nM + 1, 0, 0, "0"))
    elseif is_x(p) then
      add(">=", text_of(nM, nm, 0, lower_pre)); add("<", text_of(nM, nm + 1, 0, "0"))
    else
      add(">=", text_of(nM, nm, np, pre)); add("<", text_of(nM, nm + 1, 0, "0"))
    end
  elseif op == "^" then
    if is_x(M) then
      out[#out + 1] = ANY
    elseif is_x(m) then
      add(">=", text_of(nM, 0, 0, lower_pre)); add("<", text_of(nM + 1, 0, 0, "0"))
    elseif is_x(p) then
      add(">=", text_of(nM, nm, 0, lower_pre))
      if nM == 0 then add("<", text_of(0, nm + 1, 0, "0")) else add("<", text_of(nM + 1, 0, 0, "0")) end
    else
      add(">=", text_of(nM, nm, np, pre))
      if nM == 0 and nm == 0 then
        add("<", text_of(0, 0, np + 1, "0"))
      elseif nM == 0 then
        add("<", text_of(0, nm + 1, 0, "0"))
      else
        add("<", text_of(nM + 1, 0, 0, "0"))
      end
    end
  else
    local any_x = is_x(M) or is_x(m) or is_x(p)
    if op == "=" and any_x then op = "" end
    if is_x(M) then
      if op == ">" or op == "<" then out[#out + 1] = NOTHING else out[#out + 1] = ANY end
    elseif op ~= "" and any_x then
      if is_x(m) then nm = 0 end
      np = 0
      local upper_pre = lower_pre
      if op == ">" then
        op = ">="
        if is_x(m) then nM, nm = nM + 1, 0 else nm = nm + 1 end
      elseif op == "<=" then
        op = "<"
        if is_x(m) then nM = nM + 1 else nm = nm + 1 end
      end
      if op == "<" then upper_pre = "0" end
      add(op, text_of(nM, nm, np, upper_pre))
    elseif is_x(m) then
      add(">=", text_of(nM, 0, 0, lower_pre)); add("<", text_of(nM + 1, 0, 0, "0"))
    elseif is_x(p) then
      add(">=", text_of(nM, nm, 0, lower_pre)); add("<", text_of(nM, nm + 1, 0, "0"))
    else
      local text = text_of(nM, nm, np, pre)
      if op == ">=" and text == "0.0.0" and include_pre then text = "0.0.0-0" end
      add(op == "=" and "" or op, text)
    end
  end
  return true
end

-- "A - B" into primitive comparators; false when malformed.
local function hyphen(from, to, out, include_pre)
  local fM, fm, fp, fpre = partial(from)
  local tM, tm, tp, tpre = partial(to)
  if not fM or not tM then return false end
  local function add(o, text) out[#out + 1] = assert(comparator(o, text)) end
  local lower_pre = include_pre and "0" or nil
  if is_x(fM) then -- no lower bound
  elseif is_x(fm) then
    add(">=", text_of(tonumber(fM), 0, 0, lower_pre))
  elseif is_x(fp) then
    add(">=", text_of(tonumber(fM), tonumber(fm), 0, lower_pre))
  else
    add(">=", text_of(tonumber(fM), tonumber(fm), tonumber(fp), fpre or lower_pre))
  end
  if is_x(tM) then -- no upper bound
  elseif is_x(tm) then
    add("<", text_of(tonumber(tM) + 1, 0, 0, "0"))
  elseif is_x(tp) then
    add("<", text_of(tonumber(tM), tonumber(tm) + 1, 0, "0"))
  elseif tpre then
    add("<=", text_of(tonumber(tM), tonumber(tm), tonumber(tp), tpre))
  elseif include_pre then
    add("<", text_of(tonumber(tM), tonumber(tm), tonumber(tp) + 1, "0"))
  else
    add("<=", text_of(tonumber(tM), tonumber(tm), tonumber(tp)))
  end
  if #out == 0 then out[1] = ANY end
  return true
end

-- One `||`-separated set into a list of primitive comparators, or nil.
local function parse_set(text, include_pre)
  text = text:match("^%s*(.-)%s*$")
  local out = {}
  local from, to = text:match("^(%S+)%s+%-%s+(%S+)$")
  if from then
    return hyphen(from, to, out, include_pre) and out or nil
  end
  if text == "" then return { ANY } end
  -- Join operators to their versions (">= 1.0.0" → ">=1.0.0").
  text = text:gsub("([<>=~^]+)%s+", "%1")
  for token in text:gmatch("%S+") do
    if not desugar(token, out, include_pre) then return nil end
  end
  return out
end

--- The options of [`range`], [`satisfies`], [`max_satisfying`] and [`min_satisfying`].
---@class std.semver.range_options
---@field include_prerelease? boolean lets prereleases match any comparator; default `false`

--- Parses a range such as `^1.2.0 || ~2.0` into a range that versions are tested against.
---
--- The range follows npm's grammar: comparators, `||`, `x` ranges, `~`, `^`
--- and hyphen ranges. Use [`Range:test`] or [`satisfies`] to match versions.
---
--- # Examples
---
--- ```lua
--- local r = assert(semver.range("^1.2.0 || ~2.0"))
--- r:test("1.9.0") --> true
--- r:test("2.0.5") --> true
--- r:test("3.0.0") --> false
--- ```
---
--- With `include_prerelease`, a prerelease matches any comparator:
---
--- ```lua
--- semver.range(">=1.0.0", { include_prerelease = true }):test("1.1.0-rc.1") --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: `s` is not a range.
---
--- ```lua
--- local r, message, code = semver.range("1.x.2")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- semver.range({})
--- ```
---@param s string the range text
---@param opts? std.semver.range_options
---@return std.semver.range? range the parsed range, or `nil`
---@return string? message why `s` is not a range
---@return string? code a stable code (see Errors)
function semver.range(s, opts)
  check_string(s, 1, "range")
  local include_pre = opts and opts.include_prerelease or false
  local sets = {}
  for part in (s .. "||"):gmatch("(.-)||") do
    local set = parse_set(part, include_pre)
    if not set then return invalid("range", "not a range", s) end
    sets[#sets + 1] = set
  end
  return (setmetatable({ sets = sets, include_pre = include_pre, text = s }, Range))
end

local function test_comparator(c, version)
  if c.any then return true end
  local cmp = compare(version, c.version)
  if c.op == "" then return cmp == 0 end
  if c.op == ">" then return cmp > 0 end
  if c.op == ">=" then return cmp >= 0 end
  if c.op == "<" then return cmp < 0 end
  return cmp <= 0 -- "<="
end

local function test_set(set, version, include_pre)
  for _, c in ipairs(set) do
    if not test_comparator(c, version) then return false end
  end
  if #version.prerelease > 0 and not include_pre then
    -- A prerelease matches only through a comparator of the same
    -- major.minor.patch that has a prerelease too.
    for _, c in ipairs(set) do
      local cv = c.version
      if not c.any and #cv.prerelease > 0 and cv.major == version.major and cv.minor == version.minor
        and cv.patch == version.patch then
        return true
      end
    end
    return false
  end
  return true
end

--- Returns `true` if the version `v` is in the range; `false` for a malformed version.
---
--- # Examples
---
--- ```lua
--- local r = semver.range("~1.2")
--- r:test("1.2.9") --> true
--- r:test("1.3.0") --> false
--- r:test("not a version") --> false
--- ```
---@param v string|std.semver.version the version to test
---@return boolean
function Range:test(v)
  local version = getmetatable(v) == Version and v or (type(v) == "string" and parse_strict(v))
  if not version then return false end
  for _, set in ipairs(self.sets) do
    if test_set(set, version, self.include_pre) then return true end
  end
  return false
end

--- The range's source text, such as `^1.2.0 || ~2.0`.
---
--- # Examples
---
--- ```lua
--- tostring(semver.range("^1.2.0")) --> "^1.2.0"
--- ```
---@return string
function Range:__tostring() return self.text end

---@return std.semver.range? range
---@return string? message
---@return string? code
local function to_range(range, opts, func)
  if getmetatable(range) == Range then return range end
  check_string(range, 2, func)
  return semver.range(range, opts)
end

--- Returns `true` if the version `v` is in `range`; `false` for a malformed version.
---
--- A malformed range is not an error: the function returns `nil, message, code`.
---
--- # Examples
---
--- ```lua
--- semver.satisfies("1.4.2", "^1.2.0") --> true
--- semver.satisfies("2.0.0", "^1.2.0") --> false
--- semver.satisfies("not a version", "^1.2.0") --> false
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: `range` is not a range.
---
--- ```lua
--- local ok, message, code = semver.satisfies("1.0.0", "1.x.2")
--- code --> "invalid"
--- ```
---@param v string|std.semver.version the version to test
---@param range string|std.semver.range the range; a parsed one avoids parsing it again
---@param opts? std.semver.range_options
---@return boolean? ok whether `v` is in `range`
---@return string? message why `range` is not a range
---@return string? code a stable code (see Errors)
function semver.satisfies(v, range, opts)
  local r, message, code = to_range(range, opts, "satisfies")
  if not r then return nil, message, code end
  return r:test(v)
end

local function pick(list, range, opts, func, better)
  local r, message, code = to_range(range, opts, func)
  if not r then return nil, message, code end
  local best, best_version
  for _, item in ipairs(list) do
    local version = getmetatable(item) == Version and item or (type(item) == "string" and parse_strict(item))
    if version and r:test(version) and (not best_version or better(compare(version, best_version))) then
      best, best_version = item, version
    end
  end
  return best
end

--- Returns the highest version of `list` that is in `range`, or `nil`.
---
--- Entries that are not versions are skipped.
---
--- # Examples
---
--- ```lua
--- semver.max_satisfying({"1.2.0", "1.9.3", "2.0.0"}, "^1") --> "1.9.3"
--- semver.max_satisfying({"1.2.0"}, "^2") --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: `range` is not a range.
---
--- ```lua
--- local best, message, code = semver.max_satisfying({"1.2.0"}, "1.x.2")
--- code --> "invalid"
--- ```
---@param list (string|std.semver.version)[] the versions to choose from
---@param range string|std.semver.range the range
---@param opts? std.semver.range_options
---@return (string|std.semver.version)? best the highest matching entry, as given
---@return string? message why `range` is not a range
---@return string? code a stable code (see Errors)
function semver.max_satisfying(list, range, opts)
  return pick(list, range, opts, "max_satisfying", function(c) return c > 0 end)
end

--- Returns the lowest version of `list` that is in `range`, or `nil`.
---
--- Entries that are not versions are skipped.
---
--- # Examples
---
--- ```lua
--- semver.min_satisfying({"1.2.0", "1.9.3", "2.0.0"}, "^1") --> "1.2.0"
--- semver.min_satisfying({"1.2.0"}, "^2") --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: `range` is not a range.
---
--- ```lua
--- local best, message, code = semver.min_satisfying({"1.2.0"}, "1.x.2")
--- code --> "invalid"
--- ```
---@param list (string|std.semver.version)[] the versions to choose from
---@param range string|std.semver.range the range
---@param opts? std.semver.range_options
---@return (string|std.semver.version)? best the lowest matching entry, as given
---@return string? message why `range` is not a range
---@return string? code a stable code (see Errors)
function semver.min_satisfying(list, range, opts)
  return pick(list, range, opts, "min_satisfying", function(c) return c < 0 end)
end

return semver
