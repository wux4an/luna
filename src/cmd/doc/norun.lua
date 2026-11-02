-- The ```lua no-run blocks of the docs, checked but never run
-- (internals/specs/luna-doc.md, Doctests; rustdoc's `no_run`): each block is a
-- file of its own, with its hidden lines and its implicit module local,
-- that luna lint's engine checks; each diagnostic is given back at the
-- line and column of the comment it comes from. Style, pedantic and doc
-- lints do not apply to a fragment; the rest keep their levels, so a
-- block that does not parse, or uses a name nothing defines, fails.
local fs = require("@std.fs")
local doctest = require("luna.cmd.doc.doctest")

local norun = {}

-- Groups that say nothing of an example's correctness.
local QUIET = { style = true, pedantic = true, doc = true }

---The diagnostics of model `m`'s no-run blocks, as luna lint's (`file`
---absolute, at the comment's line), with `levels` (luna lint's) but the
---quiet groups allowed. nil and a message (and a code) when LuaLS cannot
---run.
---@param m table
---@param opts {root: string, levels: table<string, string>, project?: table, language?: string, private?: boolean, guides?: string}
---@return table[]? diagnostics
---@return string? message
---@return string? code
function norun.check(m, opts)
  local cases = doctest.collect(m,
    { root = opts.root, private = opts.private, guides = opts.guides, kinds = { ["no-run"] = true }, cases = true })
  if #cases == 0 then return {} end
  local dir = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-norun-" }))))
  -- Line 1 holds the implicit local; the block's line k is line k + 1.
  for i, case in ipairs(cases) do
    local lines = { doctest.implicit(case) }
    for _, l in ipairs(case.block.lines) do lines[#lines + 1] = l.text end
    assert(fs.write(dir .. "/" .. i .. ".lua", table.concat(lines, "\n") .. "\n"))
  end
  local codes = require("luna.cmd.diagnostics.codes")
  local levels = {}
  for name, level in pairs(opts.levels) do
    local entry = codes.get(name)
    levels[name] = entry and QUIET[entry.group] and "allow" or level
  end
  local found, err, code = require("luna.cmd.lint.engine").run({
    paths = { dir }, levels = levels, project = opts.project, language = opts.language,
  })
  if not found then
    fs.remove(dir, { recursive = true })
    return nil, err, code
  end
  local out, sources = {}, {}
  for _, d in ipairs(found) do
    local index = tonumber(d.file:match("/(%d+)%.lua$"))
    local case = index and cases[index]
    local l = case and case.block.lines[d.line - 1]
    if l then
      local file = opts.root .. "/" .. case.file
      if not sources[file] then
        local lines = {}
        for line in ((fs.read(file) or "") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
        sources[file] = lines
      end
      -- Where the code starts in the comment's line (`--- ` before it).
      local text = sources[file][l.line] or ""
      local at = l.text ~= "" and text:find(l.text, 1, true) or nil
      local shift = at and at - 1 or 0
      local one_line = d.end_line == d.line
      d.file, d.line, d.end_line = file, l.line, l.line
      d.column, d.end_column = d.column + shift, (one_line and d.end_column or d.column) + shift
      d.fix, d.fix_text, d.fix_insert = nil, nil, nil
      out[#out + 1] = d
    end
  end
  fs.remove(dir, { recursive = true })
  return out
end

return norun
