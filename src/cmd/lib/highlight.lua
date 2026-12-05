-- Lua source as colored tokens, for the code blocks luna prints
-- (luna.cmd.lib.markdown: `luna --explain`). Internal: not part of @std.
--
-- Adapted from Lite XL's tokenizer (data/core/tokenizer.lua) and its Lua
-- syntax (data/plugins/language_lua.lua), MIT license: Copyright (c) 2020
-- rxi, 2020-2022 Francesco Abbate, 2022-present Lite XL Team. What
-- changed: Lua 5.1 (no goto), byte positions instead of Lite XL's string
-- extensions, the whole text at once (no per-line editor state), long
-- brackets with `=` levels, and no time budget.
local highlight = {}

---The style of each kind of token, as `@std.color.paint` takes it: named colors, so the terminal's theme
---picks the shades (they read on dark and light backgrounds). `luna --explain`'s code blocks and the
---REPL's editor use these.
highlight.styles = {
  keyword = { fg = "magenta", bold = true },
  keyword2 = { fg = "cyan" },
  literal = { fg = "yellow" },
  string = { fg = "green" },
  comment = { fg = "bright_black", italic = true },
  number = { fg = "yellow" },
  operator = { fg = "red" },
  ["function"] = { fg = "blue" },
}

-- A rule is a pattern (anchored at the position) or a delimited span
-- {open, close, escape}; `type` names the token, or one per capture
-- before a `()` position capture (a function name and what follows).
local RULES = {
  { span = { '"', '"', "\\" }, type = "string" },
  { span = { "'", "'", "\\" }, type = "string" },
  { long = true, comment = true, type = "comment" },
  { pattern = "%-%-[^\n]*", type = "comment" },
  { long = true, type = "string" },
  { pattern = "0[xX]%x+", type = "number" },
  { pattern = "%d+%.?%d*[eE][-+]?%d+", type = "number" },
  { pattern = "%d+%.?%d*", type = "number" },
  { pattern = "%.%d+[eE][-+]?%d+", type = "number" },
  { pattern = "%.%d+", type = "number" },
  { pattern = "%.%.%.?", type = "operator" },
  { pattern = "[<>~=]=", type = "operator" },
  { pattern = "[%+%-=/%*%^%%#<>]", type = "operator" },
  { pattern = "[%a_][%w_]*()%s*%f[(\"'{]", type = { "function", "normal" } },
  { pattern = "[%a_][%w_]*", type = "symbol" },
}

-- Words with a type of their own (Lite XL's `symbols`).
local SYMBOLS = {
  ["if"] = "keyword",
  ["then"] = "keyword",
  ["else"] = "keyword",
  ["elseif"] = "keyword",
  ["end"] = "keyword",
  ["do"] = "keyword",
  ["function"] = "keyword",
  ["repeat"] = "keyword",
  ["until"] = "keyword",
  ["while"] = "keyword",
  ["for"] = "keyword",
  ["break"] = "keyword",
  ["return"] = "keyword",
  ["local"] = "keyword",
  ["in"] = "keyword",
  ["not"] = "keyword",
  ["and"] = "keyword",
  ["or"] = "keyword",
  ["self"] = "keyword2",
  ["true"] = "literal",
  ["false"] = "literal",
  ["nil"] = "literal",
  ["require"] = "keyword2",
}

-- Where a long bracket opened at `at` (`[[`, `[==[`, after `--` for a
-- comment) ends: the last byte, or the text's end when it is unclosed.
local function long_bracket(code, at, comment)
  local start = comment and at + 2 or at
  if comment and code:sub(at, at + 1) ~= "--" then return nil end
  local eq = code:match("^%[(=*)%[", start)
  if not eq then return nil end
  local _, close = code:find("]" .. eq .. "]", start, true)
  return close or #code
end

-- Where a span opened at `at` ends (its closing delimiter, an escaped one
-- skipped; a string never runs past its line).
local function span_end(code, at, open, close, escape)
  if code:sub(at, at + #open - 1) ~= open then return nil end
  local i = at + #open
  while i <= #code do
    local c = code:sub(i, i)
    if c == escape then
      i = i + 2
    elseif c == close then
      return i
    elseif c == "\n" then
      return i - 1
    else
      i = i + 1
    end
  end
  return #code
end

---The tokens of Lua `code`, in order: `{type, text}`. Their texts joined
---are `code` (nothing is dropped); the types are Lite XL's (`normal`,
---`keyword`, `keyword2`, `literal`, `string`, `comment`, `number`,
---`operator`, `function`, `symbol`).
---@param code string
---@return {[1]: string, [2]: string}[]
function highlight.tokens(code)
  local tokens = {}
  local function push(kind, text)
    if text == "" then return end
    if kind == "symbol" or kind == "function" then kind = SYMBOLS[text] or (kind == "symbol" and "normal" or kind) end
    -- A run of one kind is kept in parts and joined once (appending
    -- to one string would be quadratic).
    local last = tokens[#tokens]
    if last and last[1] == kind then
      last.parts[#last.parts + 1] = text
    else
      tokens[#tokens + 1] = { kind, parts = { text } }
    end
  end
  for _, rule in ipairs(RULES) do
    if rule.pattern then rule.anchored = "^" .. rule.pattern end
  end
  local i = 1
  while i <= #code do
    -- Spaces and punctuation no rule starts with: one normal run.
    local _, plain = code:find("^[%s,;(){}%]:]+", i)
    local matched = plain ~= nil
    if plain then
      push("normal", code:sub(i, plain))
      i = plain + 1
    end
    for _, rule in ipairs(matched and {} or RULES) do
      local stop
      if rule.long then
        stop = long_bracket(code, i, rule.comment)
      elseif rule.span then
        stop = span_end(code, i, rule.span[1], rule.span[2], rule.span[3])
      else
        local s, e, split = code:find(rule.anchored, i)
        if s then
          if type(rule.type) == "table" then
            push(rule.type[1], code:sub(i, split - 1))
            push(rule.type[2], code:sub(split, e))
          else
            push(rule.type, code:sub(i, e))
          end
          i, matched = e + 1, true
        end
      end
      if stop then
        push(rule.type, code:sub(i, stop))
        i, matched = stop + 1, true
      end
      if matched then break end
    end
    if not matched then
      push("normal", code:sub(i, i))
      i = i + 1
    end
  end
  for _, token in ipairs(tokens) do
    token[2] = table.concat(token.parts)
    token.parts = nil
  end
  return tokens
end

return highlight
