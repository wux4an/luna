-- @std.template's translator (internals/specs/std-template.md): a template's
-- source to the Lua chunk it compiles to, line k of the template being
-- line k of the chunk. Shared by the module and by luna lsp's plugin for
-- LuaLS (internals/specs/luna-lsp.md), which runs it in LuaLS's Lua 5.5: plain
-- string handling that works the same on 5.1 and 5.5.
--
-- The chunk comes as pieces `{start, finish, text}` covering the source
-- in order (bytes `start`..`finish`; `finish = start - 1` for text that
-- is only inserted): their texts joined are the chunk, and the code
-- inside tags is a piece whose text is the source's own, so an editor can
-- map every position of the code back to the template.
local translate = {}

-- Where Lua code of a tag ends in a line comment, the comment rewritten as
-- a long comment, so what follows on the same line is still code. Skips
-- strings and long brackets; leaves malformed code for the compiler.
local function close_comment(code)
  local i, n = 1, #code
  while i <= n do
    local c = code:sub(i, i)
    if c == "-" and code:sub(i + 1, i + 1) == "-" then
      local level = code:match("^%[(=*)%[", i + 2)
      if level then
        local close = code:find("]" .. level .. "]", i + 2, true)
        if not close then return code end
        i = close + #level + 2
      else
        local eol = code:find("\n", i + 2, true)
        if eol then
          i = eol + 1
        else
          local text = code:sub(i + 2)
          local eq = ""
          while (text .. "]"):find("]" .. eq .. "]", 1, true) do eq = eq .. "=" end
          return code:sub(1, i - 1) .. "--[" .. eq .. "[" .. text .. "]" .. eq .. "]"
        end
      end
    elseif c == '"' or c == "'" then
      i = i + 1
      while i <= n do
        local d = code:sub(i, i)
        if d == "\\" then i = i + 1 elseif d == c or d == "\n" then break end
        i = i + 1
      end
      i = i + 1
    elseif c == "[" and code:match("^%[=*%[", i) then
      local level = code:match("^%[(=*)%[", i)
      local close = code:find("]" .. level .. "]", i + 2 + #level, true)
      if not close then return code end
      i = close + #level + 2
    else
      i = i + 1
    end
  end
  return code
end

local function line_at(source, pos)
  local _, count = source:sub(1, pos - 1):gsub("\n", "")
  return count + 1
end

-- A string as a Lua literal, the same on 5.1 and 5.5 (unlike %q): a line
-- break is `\` and the line break, so lines stay 1:1.
local function quote(s)
  return '"' .. s:gsub('[%z\1-\31"\\\127]', function(c)
    if c == "\n" then return "\\\n" end
    if c == '"' or c == "\\" then return "\\" .. c end
    return ("\\%03d"):format(c:byte())
  end) .. '"'
end

-- The declarations of a template: `---@param name type` (its inputs,
-- `name?` for an optional one) and `---@helper name type` (a name of
-- opts.helpers) lines of its first code block, a description after `#`.
-- Returns {params, helpers} (lists of {name, optional, type, line}), or
-- nil and an error message.
local function declarations(body, name, line)
  local params, helpers = {}, {}
  for text in (body .. "\n"):gmatch("(.-)\n") do
    local tag, decl, optional, kind = text:match("^%s*%-%-%-%s*@(%a+)%s+([%a_][%w_]*)(%??)%s+(.-)%s*$")
    if not tag then
      tag, decl = text:match("^%s*%-%-%-%s*@(%a+)%s+([%a_][%w_]*)%??%s*$")
      kind, optional = "", ""
    end
    if tag == "param" or tag == "helper" then
      kind = kind:gsub("%s*#.*$", "")
      local what = tag == "param" and "input" or "helper"
      if kind == "" or kind:find("]]", 1, true) or (tag == "helper" and optional == "?") then
        return nil, ("%s:%d: bad type for %s '%s'"):format(name, line, what, decl)
      end
      local list = tag == "param" and params or helpers
      list[#list + 1] = { name = decl, optional = optional == "?", type = kind, line = line }
    end
    line = line + 1
  end
  return { params = params, helpers = helpers }
end

-- The declaration lines of the first block as plain comments (`-- @param`,
-- the same length): LuaLS would read them as annotations of nothing.
local function plain(body)
  return (body:gsub("[^\n]+", function(line)
    local tag = line:match("^%s*%-%-%-%s*@(%a+)")
    if tag == "param" or tag == "helper" then return (line:gsub("%-%-%-", "-- ", 1)) end
  end))
end

-- The first line's prefix: the output functions, the data and, with
-- declared inputs, the template functions, the helpers and the inputs as
-- locals typed for LuaLS with inline casts (`--[[@as T ]]`).
local function preamble(decl)
  local params, helpers = decl and decl.params or {}, decl and decl.helpers or {}
  if #params == 0 and #helpers == 0 then return "local _p, _e, _r = ...;" end
  local parts = { "local _p, _e, _r, _d0, _t0, _h = ...;" }
  if #params > 0 then
    local fields, names, values = {}, {}, {}
    for i, param in ipairs(params) do
      fields[i] = param.name .. (param.optional and "?" or "") .. ": " .. param.type
      names[i], values[i] = param.name, "_d." .. param.name
    end
    parts[#parts + 1] = ("local _d = _d0 --[[@as {%s} ]];"):format(table.concat(fields, ", "))
    parts[#parts + 1] = "local _t = _t0 --[[@as std.template.env ]];"
    parts[#parts + 1] = "local include, layout, escape, raw = _t.include, _t.layout, _t.escape, _t.raw;"
    for _, helper in ipairs(helpers) do
      parts[#parts + 1] = ("local %s = _h.%s --[[@as %s ]];"):format(helper.name, helper.name, helper.type)
    end
    parts[#parts + 1] = ("local %s = %s;"):format(table.concat(names, ", "), table.concat(values, ", "))
  else
    for _, helper in ipairs(helpers) do
      parts[#parts + 1] = ("local %s = _h.%s --[[@as %s ]];"):format(helper.name, helper.name, helper.type)
    end
  end
  return table.concat(parts, " ")
end

---@class std.template.chunk
---@field code string the Lua chunk
---@field decl {params: table[], helpers: table[]} the declarations (empty lists when there are none)
---@field pieces {start: integer, finish: integer, text: string, code: boolean}[] `code`: the source's own Lua
---@field tags {[1]: integer, [2]: integer}[] the bodies of the tags with Lua (`<% %>`, `<%= %>`, `<%- %>`), from their first byte to their last (an empty one ends before it starts)

---The chunk of `source` (`name` in errors), or nil and an error message
---(`name:line: unclosed <%=`, a bad type).
---@param source string
---@param name string
---@return std.template.chunk? chunk
---@return string? err
function translate.chunk(source, name)
  -- Items in source order: {start, finish, text, code}.
  local items, tags = {}, {}
  local decl
  -- The pieces of one tag (or one run of text) share a group: spaces go
  -- between groups, never inside one (`_e(name);`).
  local group = 0
  local function item(start, finish, text, code)
    items[#items + 1] = { start = start, finish = finish, text = text, code = code or false, group = group }
  end
  local text, text_start = {}, 1
  local function flush(before)
    local s = table.concat(text)
    text = {}
    group = group + 1
    if before >= text_start then item(text_start, before, s ~= "" and ("_p(" .. quote(s) .. ");") or "") end
  end
  -- A tag's code, the spaces and tabs around it left out (pieces of no
  -- text), `wrap` around it (`_e(`, `);`) or nothing.
  local function code_item(from, to, body)
    local lead = #body:match("^[ \t]*")
    local trail = #body:sub(lead + 1):match("[ \t]*$")
    local inner = body:sub(lead + 1, #body - trail)
    if lead > 0 then item(from, from + lead - 1, "") end
    if inner ~= "" then
      local closed = close_comment(inner)
      item(from + lead, from + lead + #inner - 1, closed, closed == inner)
    end
    if trail > 0 then item(to - trail + 1, to, "") end
  end
  local pos = 1
  while true do
    local open = source:find("<%", pos, true)
    if not open then
      text[#text + 1] = source:sub(pos)
      break
    end
    text[#text + 1] = source:sub(pos, open - 1)
    local kind = source:sub(open + 2, open + 2)
    if kind == "%" then
      text[#text + 1] = "<%"
      pos = open + 3
    else
      local start = (kind == "=" or kind == "-" or kind == "#") and open + 3 or open + 2
      local close = source:find("%>", start, true)
      if not close then
        local tag = "<%" .. ((kind == "=" or kind == "-" or kind == "#") and kind or "")
        return nil, ("%s:%d: unclosed %s"):format(name, line_at(source, open), tag)
      end
      local body_end, trim = close - 1, false
      if close - 1 >= start and source:sub(close - 1, close - 1) == "-" then body_end, trim = close - 2, true end
      local body = source:sub(start, body_end)
      flush(open - 1)
      group = group + 1
      if kind == "#" then
        -- Nothing but its line breaks, to keep lines 1:1.
        item(open, close + 1, ("\n"):rep(select(2, source:sub(open, close + 1):gsub("\n", ""))))
      elseif kind == "=" or kind == "-" then
        tags[#tags + 1] = { start, body_end }
        item(open, start - 1, kind == "=" and "_e(" or "_r(")
        code_item(start, body_end, body)
        item(body_end + 1, close + 1, ");")
      else
        tags[#tags + 1] = { start, body_end }
        item(open, start - 1, "")
        local done = false
        if not decl then
          local err
          decl, err = declarations(body, name, line_at(source, start))
          if not decl then return nil, err end
          local declared = plain(body)
          done = declared ~= body
          if done then
            -- The declarations as plain comments, the same length; every
            -- other line is code, the source's own.
            local lead = #body:match("^[ \t]*")
            local trail = #body:sub(lead + 1):match("[ \t]*$")
            if lead > 0 then item(start, start + lead - 1, "") end
            local inner = declared:sub(lead + 1, #declared - trail)
            local original = body:sub(lead + 1, #body - trail)
            -- close_comment changes only the last line (a line comment
            -- with nothing after it).
            local closed = close_comment(inner)
            local at = 1
            while at <= #inner do
              local eol = inner:find("\n", at, true) or #inner
              local last = eol == #inner
              local piece = last and closed:sub(at) or inner:sub(at, eol)
              local from = start + lead + at - 1
              item(from, from + eol - at, piece, piece == original:sub(at, eol))
              at = eol + 1
            end
            if trail > 0 then item(body_end - trail + 1, body_end, "") end
          end
        end
        if not done then code_item(start, body_end, body) end
        item(body_end + 1, close + 1, "")
      end
      pos = close + 2
      if trim then
        local eol = source:match("^\r?\n", pos)
        if eol then
          group = group + 1
          item(pos, pos + #eol - 1, "\n")
          pos = pos + #eol
        end
      end
      text_start = pos
    end
  end
  flush(#source)
  decl = decl or { params = {}, helpers = {} }
  -- Pieces are separated by a space, except at line breaks (no trailing
  -- spaces in the code, which editors check). The space goes into the
  -- piece before the code (a tag's opening, never the code itself).
  local pieces = { { start = 1, finish = 0, text = preamble(decl), code = false, group = 0 } }
  local last, last_group = pieces[1].text, 0
  local spaced = {} -- piece -> its text gets a space after it
  for _, it in ipairs(items) do
    if it.text ~= "" then
      if it.group ~= last_group and last:sub(-1) ~= "\n" and it.text:sub(1, 1) ~= "\n" then
        -- Before code, the space goes to the piece before it.
        spaced[it.code and pieces[#pieces] or it] = it.code and "after" or "before"
      end
      last, last_group = it.text, it.group
    end
    pieces[#pieces + 1] = it
  end
  local code = {}
  for i, piece in ipairs(pieces) do
    local where = spaced[piece]
    if where == "after" then
      piece.text = ("%s "):format(piece.text)
    elseif where == "before" then
      piece.text = (" %s"):format(piece.text)
    end
    piece.group = nil
    code[i] = piece.text
  end
  return { code = table.concat(code), decl = decl, pieces = pieces, tags = tags }
end

return translate
