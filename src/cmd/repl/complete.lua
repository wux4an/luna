-- The REPL's input logic (internals/specs/luna-repl.md): is what was typed a whole entry, an expression
-- whose value is shown, a statement, or a mistake; and which top-level locals later entries see.
-- Pure: it reads text and compiles it with Lua's own `loadstring`, nothing more.
local complete = {}

local CHUNK = "=repl"

-- Lua's error when an input ends too early: it names the end of the text.
local function at_eof(message, input)
  if message == nil or not message:find("near '<eof>'$") then return false end
  -- A string that is not closed on its line is a mistake, unless the line ends with a backslash.
  if message:find("unfinished string", 1, true) and not input:find("\\$") then return false end
  return true
end

-- An input that can only be an expression starts with a literal or a table: its own error is the one to show.
local function starts_expression(input)
  return input:find("^%s*[{\"'%d]") ~= nil or input:find("^%s*%[=*%[") ~= nil
end

---What an entry is: `"empty"`, `"expression"` (and the code that returns its values), `"statement"` (and
---the code, as typed), `"incomplete"` (it ends too early: more lines are needed) or `"error"` (and
---Lua's message, with the chunk name `repl`).
---
---The input is first tried as `return <input>`. An input is incomplete when Lua fails only because the
---text ends too early (the message ends in `near '<eof>'`): an open block, string, long comment or
---bracket, or an operator with nothing after it.
---@param input string
---@return "empty"|"expression"|"statement"|"incomplete"|"error" kind
---@return string? payload the code to run, or Lua's message (an error, or what the input still needs)
function complete.check(input)
  if input:find("^%s*$") then return "empty" end
  local as_expression = "return " .. input
  local fn, expression_error = loadstring(as_expression, CHUNK)
  if fn then return "expression", as_expression end
  local stmt_fn, statement_error = loadstring(input, CHUNK)
  if stmt_fn then return "statement", input end
  if at_eof(statement_error, input) then return "incomplete", statement_error end
  if at_eof(expression_error, input) then return "incomplete", expression_error end
  if starts_expression(input) then return "error", expression_error end
  return "error", statement_error
end

-- The tokens the rewrite needs, with their place: words, the characters that are not, and nothing for
-- strings, comments and numbers (a `local` in them is not code).
local function scan(src)
  local tokens, i, n = {}, 1, #src
  while i <= n do
    local c = src:sub(i, i)
    if c:find("%s") then
      i = i + 1
    elseif src:find("^%-%-", i) then
      local eq = src:match("^%-%-%[(=*)%[", i)
      if eq then
        local _, stop = src:find("]" .. eq .. "]", i, true)
        i = (stop or n) + 1
      else
        i = (src:find("\n", i, true) or n) + 1
      end
    elseif c == '"' or c == "'" then
      local j = i + 1
      while j <= n do
        local d = src:sub(j, j)
        if d == "\\" then
          j = j + 2
        elseif d == c or d == "\n" then
          break
        else
          j = j + 1
        end
      end
      i = j + 1
    elseif src:find("^%[=*%[", i) then
      local eq = src:match("^%[(=*)%[", i)
      local _, stop = src:find("]" .. eq .. "]", i, true)
      i = (stop or n) + 1
    elseif c:find("[%a_]") then
      local _, stop = src:find("^[%w_]+", i)
      tokens[#tokens + 1] = { text = src:sub(i, stop), from = i, to = stop, word = true }
      i = stop + 1
    elseif c:find("%d") then
      local _, stop = src:find("^[%w_.]+", i)
      i = stop + 1
    else
      tokens[#tokens + 1] = { text = c, from = i, to = i }
      i = i + 1
    end
  end
  return tokens
end

local OPEN = { ["if"] = true, ["do"] = true, ["function"] = true, ["repeat"] = true }
local CLOSE = { ["end"] = true, ["until"] = true }

---The entry with its top-level locals made the session's, and their names.
---
---`local a, b = …` and `local function f` at depth 0 (found on the tokens, not in strings or comments)
---lose their `local`; `local a, b` with no value becomes `a, b = nil, nil`. The REPL runs the code with
---an environment that sends those names to a table of the session's locals, read before the globals.
---Locals inside blocks and functions are left alone, and the text keeps its line breaks.
---@param input string
---@return string code
---@return string[] names
function complete.locals(input)
  local tokens = scan(input)
  local edits, names, depth = {}, {}, 0
  local i = 1
  while i <= #tokens do
    local token = tokens[i]
    if token.word and OPEN[token.text] then
      depth = depth + 1
    elseif token.word and CLOSE[token.text] then
      depth = depth - 1
    elseif depth == 0 and token.word and token.text == "local" then
      local nxt = tokens[i + 1]
      if nxt and nxt.word and nxt.text == "function" then
        local name = tokens[i + 2]
        if name and name.word then
          names[#names + 1] = name.text
          edits[#edits + 1] = { from = token.from, to = nxt.from - 1, text = "" }
        end
      elseif nxt and nxt.word then
        local list, j = {}, i + 1
        while tokens[j] and tokens[j].word do
          list[#list + 1] = tokens[j].text
          if tokens[j + 1] and tokens[j + 1].text == "," then
            j = j + 2
          else
            j = j + 1
            break
          end
        end
        local after = tokens[j]
        local assigned = after and after.text == "=" and input:sub(after.to + 1, after.to + 1) ~= "="
        for _, name in ipairs(list) do names[#names + 1] = name end
        edits[#edits + 1] = { from = token.from, to = nxt.from - 1, text = "" }
        if not assigned then
          local nils = {}
          for k = 1, #list do nils[k] = "nil" end
          edits[#edits + 1] = {
            from = tokens[j - 1].to + 1,
            to = tokens[j - 1].to,
            text = " = " ..
              table.concat(nils, ", "),
          }
        end
        i = j - 1
      end
    end
    i = i + 1
  end
  local out, at = {}, 1
  for _, edit in ipairs(edits) do
    out[#out + 1] = input:sub(at, edit.from - 1)
    out[#out + 1] = edit.text
    at = edit.to + 1
  end
  out[#out + 1] = input:sub(at)
  return table.concat(out), names
end

return complete
