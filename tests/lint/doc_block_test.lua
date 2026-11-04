-- luna's doc lints read an item's whole `---` block, as luna doc does
-- (internals/specs/luna-lint.md, decision 13): LuaLS binds `---@see`,
-- `---@deprecated`, `---@version`... to the statement and the rest of the
-- block to its function, and a lint that read one of them lost the other.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local CACHE = os.getenv("LUNA_CACHE_DIR")

local function lint(files, args)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local cmd = { LUNA, "lint", "-W", "doc", "--format", "short" }
  for _, a in ipairs(args or {}) do cmd[#cmd + 1] = a end
  if not files["Luna.toml"] and #(args or {}) == 0 then cmd[#cmd + 1] = "." end
  local r = assert(process.run(cmd, { cwd = dir, env = { LUNA_CACHE_DIR = CACHE }, clear_env = true, timeout = 300 }))
  fs.remove(dir, { recursive = true })
  return r.stdout
end

-- The doc lints' lines of a report.
local function doc_lines(out)
  local lines = {}
  for line in out:gmatch("[^\n]+") do
    if line:find("%[L80%d%d%]") then lines[#lines + 1] = line end
  end
  return lines
end

local FULL = {
  "---Adds one.",
  "---",
  "---```lua",
  "---m.inc(1) --> 2",
  "---```",
  "%s",
  "---@param n number the number",
  "---@return number n plus one",
  "function m.inc(n) return n + 1 end",
}

-- A module whose function has the block above, `tag` between its prose and
-- its parameters.
local function module_with(tag, shape)
  local block = table.concat(FULL, "\n"):gsub("%%s", (tag:gsub("%%", "%%%%")))
  if shape == "field" then
    block = block:gsub("function m.inc%(n%) return n %+ 1 end", "inc = function(n) return n + 1 end,")
    return "local m = {\n" .. block .. "\n}\nreturn m\n"
  elseif shape == "assigned" then
    block = block:gsub("function m.inc%(n%) return n %+ 1 end", "m.inc = function(n) return n + 1 end")
  end
  return "local m = {}\n" .. block .. "\nreturn m\n"
end

local TAGS = {
  "---@see m.dec",
  "---@deprecated",
  "---@deprecated use m.dec",
  "---@version >5.1",
  "---@nodiscard",
  "---@async",
  "---@overload fun(n: number, k: number): number",
  "---@generic T",
  "---@diagnostic disable-next-line: unused-local",
  "---@source file.lua:1",
}

test("a function's docs are its whole block, whatever annotation sits in it", function()
  -- (One run for all of them: each module is a file of one directory.)
  local files, names = {}, {}
  for i, tag in ipairs(TAGS) do
    for _, shape in ipairs({ "function", "assigned", "field" }) do
      local name = ("t%02d_%s.lua"):format(i, shape)
      files[name] = module_with(tag, shape)
      names[name] = tag .. " / " .. shape
    end
  end
  local lines = doc_lines(lint(files, { "." }))
  for _, line in ipairs(lines) do
    local name = line:match("^([^:]+):")
    test.ok(false, (names[name] or line) .. ": " .. line)
  end
  test.eq(#lines, 0)
end)

test("`---@see` above and below the parameters, and in a table's field", function()
  local text = "local m = {}\n---Adds one.\n---\n---```lua\n---m.inc(1) --> 2\n---```\n"
    .. "---@param n number the number\n---@return number n plus one\n---@see m.dec\n"
    .. "function m.inc(n) return n + 1 end\nreturn m\n"
  test.eq(doc_lines(lint({ ["m.lua"] = text }, { "m.lua" })), {})
  test.eq(doc_lines(lint({ ["m.lua"] = module_with("---@see m.dec", "field") }, { "m.lua" })), {})
end)

test("the lints still fire when the block lacks what they look for", function()
  -- No prose: only annotations (and so no example).
  local lines = doc_lines(lint({ ["m.lua"] = "local m = {}\n---@see m.dec\nfunction m.inc() end\nreturn m\n" },
    { "m.lua" }))
  local found = {}
  for _, line in ipairs(lines) do found[#found + 1] = line:match("%[(L%d+)%]") end
  table.sort(found)
  test.eq(found, { "L8050", "L8055" })
  -- Prose, a `---@see`, and nothing else: no example, no `---@return`.
  lines = doc_lines(lint({
    ["m.lua"] = "local m = {}\n---Adds.\n---@see m.dec\nfunction m.inc(n) return n end\nreturn m\n",
  }, { "m.lua" }))
  local codes = {}
  for _, line in ipairs(lines) do codes[#codes + 1] = line:match("%[(L%d+)%]") end
  table.sort(codes)
  test.eq(codes, { "L8051", "L8052", "L8055" })
end)
