-- Splits command lines into words, and quotes words, as a POSIX shell reads them, without
-- running a shell.
--
-- Nothing is expanded: `$VAR`, globs, `~` and command substitutions stay as they are
-- written. [`split`] reads the quotes and backslashes of a command line, and [`join`]
-- writes words so that a shell reads them back unchanged.
--
-- # Examples
--
-- ```lua
-- local shlex = require("@std.shlex")
-- shlex.split([[cc -o "my app" main.c]]) --> {"cc", "-o", "my app", "main.c"}
-- shlex.join({"echo", "a b", "$HOME"}) --> [[echo 'a b' '$HOME']]
-- ```
--
-- # Topics
--
-- ## Splitting and quoting
-- - [`split`]
-- - [`quote`]
-- - [`join`]

-- Developer notes: a Lua module with a small state machine. The spec is
-- internals/specs/std-shlex.md.

---@class std.shlex
local shlex = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

-- Characters a backslash escapes inside double quotes.
local DOUBLE_ESCAPES = { ['"'] = true, ["\\"] = true, ["$"] = true, ["`"] = true }
local BLANK = { [" "] = true, ["\t"] = true, ["\n"] = true }

--- The options of [`split`].
---@class std.shlex.split_options
---@field comments? boolean makes a `#` that starts a word a comment, up to the end of the line; default `false`

--- Returns the words of the command line `s`, split with POSIX shell quoting.
---
--- Single quotes keep their text literally. In double quotes, a backslash escapes `"`, `\`,
--- `$`, a backtick and a newline. Outside quotes, a backslash escapes the next character, and
--- a backslash before a newline joins the two lines. With `comments`, a `#` that starts a word
--- is a comment up to the end of the line.
---
--- # Examples
---
--- ```lua
--- shlex.split([[cc -o "my app" main.c 'a b' c\ d]]) --> {"cc", "-o", "my app", "main.c", "a b", "c d"}
--- shlex.split("echo # note\nls", {comments = true}) --> {"echo", "ls"}
--- ```
---
--- A quote that is not closed:
---
--- ```lua
--- local words, message, code = shlex.split("echo 'open")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a quote is not closed, or the text ends with a backslash. The message gives the position.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the command line
---@param opts? std.shlex.split_options
---@return string[]? words the words, in order
---@return string? message why it failed, with the position
---@return string? code `invalid` when the command line is not valid
function shlex.split(s, opts)
  check_string(s, 1, "split")
  local comments = opts and opts.comments
  local words, word, in_word = {}, {}, false
  local i, n = 1, #s
  local function finish()
    if in_word then words[#words + 1] = table.concat(word) end
    word, in_word = {}, false
  end
  while i <= n do
    local c = s:sub(i, i)
    if BLANK[c] then
      finish()
      i = i + 1
    elseif c == "#" and comments and not in_word then
      local newline = s:find("\n", i, true)
      i = newline and newline + 1 or n + 1
    elseif c == "\\" then
      if i == n then
        return nil, ("shlex.split: trailing backslash at position %d"):format(i), "invalid"
      end
      local next_ = s:sub(i + 1, i + 1)
      if next_ ~= "\n" then
        word[#word + 1] = next_
        in_word = true
      end
      i = i + 2
    elseif c == "'" then
      local close = s:find("'", i + 1, true)
      if not close then
        return nil, ("shlex.split: unterminated single quote at position %d"):format(i), "invalid"
      end
      word[#word + 1] = s:sub(i + 1, close - 1)
      in_word = true
      i = close + 1
    elseif c == '"' then
      local start = i
      i = i + 1
      in_word = true
      while true do
        if i > n then
          return nil, ("shlex.split: unterminated double quote at position %d"):format(start), "invalid"
        end
        local d = s:sub(i, i)
        if d == '"' then
          i = i + 1
          break
        elseif d == "\\" and i < n and (DOUBLE_ESCAPES[s:sub(i + 1, i + 1)] or s:sub(i + 1, i + 1) == "\n") then
          if s:sub(i + 1, i + 1) ~= "\n" then word[#word + 1] = s:sub(i + 1, i + 1) end
          i = i + 2
        else
          word[#word + 1] = d
          i = i + 1
        end
      end
    else
      word[#word + 1] = c
      in_word = true
      i = i + 1
    end
  end
  finish()
  return words
end

--- Returns `word` unchanged when it has only safe characters, or else in single quotes.
---
--- The safe characters are letters, digits and `@%+=:,./_-`. An empty word becomes `''`, and a
--- single quote inside the word is written as `'"'"'`, so a shell reads the word back unchanged.
---
--- # Examples
---
--- ```lua
--- shlex.quote("it's") --> [['it'"'"'s']]
--- shlex.quote("plain.txt") --> "plain.txt"
--- shlex.quote("") --> "''"
--- ```
---
--- # Raises
---
--- Raises if `word` is not a string.
---@param word string the word to quote
---@return string quoted the word, quoted if needed
function shlex.quote(word)
  check_string(word, 1, "quote")
  if word ~= "" and not word:find("[^%w@%%+=:,./_%-]") then return word end
  return "'" .. word:gsub("'", [['"'"']]) .. "'"
end

--- Returns the words quoted as by [`quote`] and joined by spaces.
---
--- `shlex.split(shlex.join(words))` gives `words` back, for any list of strings.
---
--- # Examples
---
--- ```lua
--- shlex.join({"echo", "a b", "$HOME"}) --> [[echo 'a b' '$HOME']]
--- shlex.split(shlex.join({"a b", "c"})) --> {"a b", "c"}
--- ```
---
--- # Raises
---
--- Raises if `words` is not a table, or if an item is not a string.
---@param words string[] the words to join
---@return string line the words, quoted and joined by spaces
function shlex.join(words)
  if type(words) ~= "table" then error("bad argument #1 to 'join' (table expected)", 2) end
  local out = {}
  for i, word in ipairs(words) do
    if type(word) ~= "string" then
      error(("bad argument #1 to 'join' (string expected at index %d, got %s)"):format(i, type(word)), 2)
    end
    out[i] = shlex.quote(word)
  end
  return table.concat(out, " ")
end

return shlex
