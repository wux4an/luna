-- luna doc's doctests (internals/specs/luna-doc.md, Doctests): the ```lua blocks
-- of the docs of a project (its public items, its modules, its guides and
-- the files `---@example` names) as @std.test programs, one per source
-- file. A program has the lines of its file: a block's code sits on the
-- lines it has in the file, the test around it on its fences, so an error
-- names the file and the line of the comment (`src/greet.lua:12`).
--   model -> blocks per file -> programs (luna test runs them, --doc)
local fs = require("@std.fs")
local comments = require("luna.cmd.doc.comments")

local doctest = {}

local KINDS = { ["no-run"] = true, ignore = true, ["should-raise"] = true }

-- The lines of `texts` (Lua, one per item) that start inside a long
-- string or comment (`[[` on an earlier line).
local function inside_long(texts)
  local inside, line = {}, 1
  for _, token in ipairs(require("luna.cmd.lib.highlight").tokens(table.concat(texts, "\n"))) do
    local _, breaks = token[2]:gsub("\n", "")
    if (token[1] == "string" or token[1] == "comment") and breaks > 0 then
      for k = line + 1, line + breaks do inside[k] = true end
    end
    line = line + breaks
  end
  return inside
end

---Which lines of a Lua block are hidden (`# `, or a lone `#`, as
---rustdoc's): a flag per line. A line inside a long string (Markdown or
---TOML in `[[…]]`) is its text, never hidden.
---@param texts string[]
---@return boolean[]
function doctest.hidden(texts)
  local flags, code = {}, {}
  for i, text in ipairs(texts) do
    local inside = false
    if i > 1 then
      code[i] = ""
      inside = inside_long(code)[i] == true
    end
    flags[i] = not inside and (text == "#" or text:match("^# ") ~= nil)
    code[i] = flags[i] and text:gsub("^# ?", "") or text
  end
  return flags
end

---The ```lua blocks of `texts` (a comment's lines without their `---`, or
---a Markdown file's lines), the first of them at line `first` of its
---file: `{kind, open, close, lines = {{text, line, hidden}…}}`, `kind`
---"run", "no-run", "ignore" or "should-raise". A block that is not closed
---is left out.
---@param texts string[]
---@param first integer
---@return table[]
function doctest.blocks(texts, first)
  local out, open = {}, nil
  for i, text in ipairs(texts) do
    local line = first + i - 1
    if open then
      -- A fence closes with one at least as long (CommonMark): a ```` block
      -- may show ``` lines.
      local fence = text:match("^%s*(```+)%s*$")
      if fence and #fence >= open.fence then
        open.close = line
        -- `# ` (or a lone `#`) hides a line that still runs (rustdoc's).
        local texts = {}
        for k, l in ipairs(open.lines) do texts[k] = l.text end
        for k, hidden in ipairs(doctest.hidden(texts)) do
          if hidden then open.lines[k].text, open.lines[k].hidden = open.lines[k].text:gsub("^# ?", ""), true end
        end
        if open.lang == "lua" then out[#out + 1] = open end
        open = nil
      else
        if text:sub(1, #open.indent) == open.indent then text = text:sub(#open.indent + 1) end
        open.lines[#open.lines + 1] = { text = text, line = line }
      end
    else
      local indent, fence, lang, info = text:match("^(%s*)(```+)%s*([%w_+-]*)%s*(.-)%s*$")
      if indent then
        local kind = "run"
        for word in info:gmatch("[^%s,]+") do
          if KINDS[word] then kind = word end
        end
        open = { lang = lang, kind = kind, open = line, lines = {}, indent = indent, fence = #fence }
      end
    end
  end
  return out
end

---The text shown for a block's lines: hidden lines left out.
---@param block table
---@return string
function doctest.shown(block)
  local out = {}
  for _, l in ipairs(block.lines) do
    if not l.hidden then out[#out + 1] = l.text end
  end
  return table.concat(out, "\n")
end

---A ```lua block's code as the docs show it: without its hidden lines.
---@param code string
---@return string
function doctest.hide_lines(code)
  local lines, out = {}, {}
  for line in (code .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  local hidden = doctest.hidden(lines)
  for i, line in ipairs(lines) do
    if not hidden[i] then out[#out + 1] = line end
  end
  return (table.concat(out, "\n"):gsub("\n$", "")) .. (code:sub(-1) == "\n" and "\n" or "")
end

---Markdown as the docs show it: the hidden lines of its ```lua blocks
---left out.
---@param text string
---@return string
function doctest.hide(text)
  local out, block, lua, fence = {}, nil, false, 0
  local function flush()
    local bodies = {}
    for i, l in ipairs(block) do bodies[i] = l:gsub("^%s*", "") end
    local hidden = lua and doctest.hidden(bodies) or {}
    for i, l in ipairs(block) do
      if not hidden[i] then out[#out + 1] = l end
    end
  end
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if not block then
      out[#out + 1] = line
      local open, lang = line:match("^%s*(```+)%s*([%w_+-]*)")
      if lang then block, lua, fence = {}, lang == "lua", #open end
    elseif #(line:match("^%s*(```+)%s*$") or "") >= fence then
      flush()
      out[#out + 1] = line
      block = nil
    else
      block[#block + 1] = line
    end
  end
  if block then flush() end
  -- (gmatch saw one more empty line than `text` has.)
  if out[#out] == "" and text:sub(-1) ~= "\n" then out[#out] = nil end
  return table.concat(out, "\n")
end

---Where the `-->` of a line of Lua starts (outside strings), and the text
---before and after it; nil when the line has none.
---@param code string
---@return string? before
---@return string? after
function doctest.arrow(code)
  local i, n = 1, #code
  while i <= n do
    local c = code:sub(i, i)
    if c == '"' or c == "'" then
      local j = i + 1
      while j <= n and code:sub(j, j) ~= c do
        if code:sub(j, j) == "\\" then j = j + 1 end
        j = j + 1
      end
      i = j
    elseif c == "[" and code:match("^%[=*%[", i) then
      local eq = code:match("^%[(=*)%[", i)
      local close = code:find("]" .. eq .. "]", i, true)
      if not close then return nil end
      i = close + #eq + 1
    elseif code:sub(i, i + 1) == "--" then
      if code:sub(i, i + 2) ~= "-->" then return nil end
      return (code:sub(1, i - 1):gsub("%s+$", "")), (code:sub(i + 3):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    i = i + 1
  end
  return nil
end

local function compiles(text)
  return (loadstring(text)) ~= nil
end

-- A Lua string literal of `s` on one line (`%q` writes a newline as a
-- backslash and a real one, which would move every line after it).
local function quote(s)
  local text = s:gsub('[\\"]', "\\%0"):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("%z", "\\0")
  return '"' .. text .. '"'
end

-- The block's code lines as the program's, each `-->` turned into a check
-- (`__doc.check(pos, function() return expr end, "expected")`): an
-- expression, `local x = expr`, or an expression that starts on an
-- earlier line. A `-->` that is none of those is left as a comment.
local function translate(block, file)
  local out = {}
  for i, l in ipairs(block.lines) do out[i] = l.text end
  if block.kind == "should-raise" then return out end
  local texts = {}
  for i, l in ipairs(block.lines) do texts[i] = l.text end
  local done, inside = {}, inside_long(texts)
  for i, l in ipairs(block.lines) do
    local code, expected = doctest.arrow(l.text)
    if inside[i] then code = nil end
    if code and expected ~= "" and code:match("%S") then
      local pos = quote(file .. ":" .. l.line)
      local want = quote(expected)
      local prefix, rhs = code:match("^(%s*local%s+[%a_][%w_,%s]*=%s*)(.+)$")
      -- (`t.x = f()` and `t[1] = f()` too.)
      if not prefix then prefix, rhs = code:match("^(%s*[%a_][%w_%.]*%b[]%s*=%s*)([^=].*)$") end
      if not prefix then prefix, rhs = code:match("^(%s*[%a_][%w_%.]*%s*=%s*)([^=].*)$") end
      local printed = code:match("^%s*print(%b())%s*$")
      if printed and compiles("return " .. printed) then
        -- Every value print gets: the arguments without print's parentheses.
        out[i] = "__doc.printed(" .. pos .. ", function() return " .. printed:sub(2, -2) .. " end, " .. want .. ")"
        done[i] = true
      elseif compiles("return " .. code) then
        out[i] = "__doc.check(" .. pos .. ", function() return " .. code .. " end, " .. want .. ")"
        done[i] = true
      elseif prefix and compiles("return " .. rhs) then
        out[i] = prefix .. "__doc.check(" .. pos .. ", function() return " .. rhs .. " end, " .. want .. ")"
        done[i] = true
      else
        -- An expression over several lines, ending on this one.
        for k = i - 1, math.max(1, i - 20), -1 do
          if done[k] then break end
          local parts = {}
          for j = k, i - 1 do parts[#parts + 1] = out[j] end
          parts[#parts + 1] = code
          if compiles("return " .. table.concat(parts, "\n")) then
            out[k] = "__doc.check(" .. pos .. ", function() return " .. out[k]
            out[i] = code .. " end, " .. want .. ")"
            for j = k, i do done[j] = true end
            break
          end
        end
      end
    end
  end
  return out
end

-- A Lua name for a module's implicit local (`fs` for @std.fs).
local KEYWORDS = {}
for word in ("and break do else elseif end false for function if in local nil not or repeat return then true until while")
:gmatch("%a+") do
  KEYWORDS[word] = true
end

local function local_name(module)
  local last = module and module:match("([%a_][%w_]*)$")
  -- (A module named like a keyword, src/repeat.lua, has no local.)
  if not last or module:match("%.lua$") or KEYWORDS[last] then return nil end
  return last
end

---A block's implicit local (`local fs = require("@std.fs");`), or "":
---the module as a local, unless the block requires it or makes a local
---of that name itself.
---@param case {module?: string, block: table}
---@return string
function doctest.implicit(case)
  local short = local_name(case.module)
  for _, l in ipairs(case.block.lines) do
    if short and (l.text:find('require("' .. case.module .. '")', 1, true)
        or l.text:find("require('" .. case.module .. "')", 1, true)
        or l.text:find("%f[%w_]local%s+[%w_,%s]*%f[%w_]" .. short .. "%f[^%w_]")) then
      short = nil
    end
  end
  return short and ("local %s = require(%s);"):format(short, quote(case.module)) or ""
end

---The program of a file: `tests` (`{name, module?, block}`, a block of
---doctest.blocks) on the lines they have in it. A block that does not
---require its module (nor makes a local of its name) gets it as a local
---(`local fs = require("@std.fs")`).
---@param file string the file's path from the project's root (chunknames, positions)
---@param tests table[]
---@return string
function doctest.program(file, tests)
  local lines, last = {}, 1
  local function put(n, text)
    lines[n] = lines[n] and lines[n] .. " " .. text or text
    if n > last then last = n end
  end
  put(1, 'local __doc = require("luna.cmd.doc.check");')
  for _, case in ipairs(tests) do
    local block = case.block
    local name = quote(case.name)
    local implicit = doctest.implicit(case)
    local code = translate(block, file)
    if block.kind == "should-raise" then
      put(block.open, ("__doc.test(%s, function() __doc.raises(%s, function() %s"):format(name,
        quote(file .. ":" .. block.open), implicit))
      put(block.close, "end) end)")
    else
      put(block.open, ("__doc.test(%s, function() %s"):format(name, implicit))
      put(block.close, "end)")
    end
    for i, l in ipairs(block.lines) do put(l.line, code[i]) end
  end
  for n = 1, last do lines[n] = lines[n] or "" end
  return table.concat(lines, "\n") .. "\n"
end

-- A file's lines, read once.
local function reader(root)
  local cache = {}
  return function(file)
    if cache[file] == nil then
      local text = fs.read(root .. "/" .. file) or ""
      local lines = {}
      for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
      if text:sub(-1) == "\n" then lines[#lines] = nil end
      cache[file] = lines
    end
    return cache[file]
  end
end

---The doctests of a model (luna.cmd.doc.model's): one entry per file,
---`{file, program, count}`, sorted by file. `opts`: `root` (the
---project's, absolute), `guides` (a directory of Markdown files,
---absolute), `private` (also the private items' examples).
---@param m table
---@param opts {root: string, guides?: string, private?: boolean, kinds?: table<string, boolean>, cases?: boolean}
---@return {file: string, program: string, count: integer}[]
function doctest.collect(m, opts)
  local root = opts.root
  local wanted = opts.kinds or { run = true, ["should-raise"] = true }
  local read = reader(root)
  local by_file, seen = {}, {}
  local function add(file, case)
    local key = file .. ":" .. case.block.open
    if seen[key] then return end
    seen[key] = true
    by_file[file] = by_file[file] or {}
    table.insert(by_file[file], case)
  end
  local function from_item(thing, name, module)
    if thing.private and not opts.private then return end
    if thing.doc_lines and thing.file then
      local lines = read(thing.file)
      local texts = {}
      for n = thing.doc_lines[1], thing.doc_lines[2] do texts[#texts + 1] = comments.text(lines[n] or "") or "" end
      for i, block in ipairs(doctest.blocks(texts, thing.doc_lines[1])) do
        if wanted[block.kind] then
          add(thing.file, { name = ("doc: %s (block %d)"):format(name, i), module = module, block = block })
        end
      end
    end
    for _, example in ipairs(thing.examples or {}) do
      local lines = read(example)
      if #lines > 0 then
        local block = { kind = "run", open = 1, close = #lines + 1, lines = {} }
        for n, text in ipairs(lines) do block.lines[n] = { text = text, line = n } end
        -- A shebang would follow the test's opening on line 1: it goes.
        if lines[1] and lines[1]:match("^#!") then block.lines[1].text = "" end
        -- The test opens on line 1, before the file's own first line.
        add(example, { name = ("doc: %s (%s)"):format(name, example), module = module, block = block })
      end
    end
  end
  for _, mod in ipairs(m.modules) do
    local module = mod.kind ~= "program" and mod.name or nil
    from_item(mod, mod.name, module)
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do from_item(item, item.path, module) end
    end
  end
  for _, ty in ipairs(m.types) do
    from_item(ty, ty.name, ty.module)
    for _, list in ipairs({ ty.methods, ty.fields, ty.metamethods }) do
      for _, item in ipairs(list) do from_item(item, item.path, ty.module) end
    end
  end
  if opts.guides and fs.is_dir(opts.guides) then
    for entry in fs.walk(opts.guides, { hidden = false }) do
      if entry.type == "file" and entry.name:match("%.md$") then
        local file = entry.path:sub(#root + 2)
        for i, block in ipairs(doctest.blocks(read(file), 1)) do
          if wanted[block.kind] then
            add(file, { name = ("doc: %s (block %d)"):format(file, i), block = block })
          end
        end
      end
    end
  end
  -- (With `cases`, the blocks themselves, not programs: luna.cmd.doc.norun.)
  if opts.cases then
    local list = {}
    for file, cases in pairs(by_file) do
      for _, case in ipairs(cases) do
        case.file = file
        list[#list + 1] = case
      end
    end
    table.sort(list, function(a, b)
      if a.file ~= b.file then return a.file < b.file end
      return a.block.open < b.block.open
    end)
    return list
  end
  local out = {}
  for file, cases in pairs(by_file) do
    table.sort(cases, function(a, b) return a.block.open < b.block.open end)
    out[#out + 1] = { file = file, program = doctest.program(file, cases), count = #cases }
  end
  table.sort(out, function(a, b) return a.file < b.file end)
  return out
end

---Whether a project may have doctests: one of its Lua files (or guides)
---has a ```lua block or an `@example` (a cheap look before the model).
---@param root string
---@param guides? string
---@return boolean
function doctest.likely(root, guides)
  local function scan(dir, pattern)
    for entry in fs.walk(dir, { hidden = false }) do
      if entry.type == "dir" and (entry.name == "dist" or entry.name == "build" or entry.name == "deps") then
        entry:skip()
      end
      if entry.type == "file" and entry.name:match(pattern) then
        local text = fs.read(entry.path) or ""
        if text:find("```lua", 1, true) or text:find("@example", 1, true) then return true end
      end
    end
    return false
  end
  return scan(root, "%.lua$") or (guides ~= nil and fs.is_dir(guides) and scan(guides, "%.md$"))
end

return doctest
