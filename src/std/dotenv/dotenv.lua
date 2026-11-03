-- Reads `.env` files: `NAME=value` lines, with the quoting and `${NAME}`
-- expansion of docker compose and the dotenv packages. [`dotenv.parse`]
-- reads text into a table; [`dotenv.load`] also sets the variables in the
-- environment.
--
-- Single quotes are literal. Double quotes take escapes and expand, over
-- several lines too. A malformed line is an error: the function returns
-- `nil, message, "invalid"`, and the message names the line.
--
-- # Examples
--
-- ```lua
-- # local fs = require("@std.fs")
-- # assert(fs.write(".env", 'PORT=8080\nURL="http://localhost:${PORT}"\n'))
-- local vars = assert(dotenv.load())
-- vars.URL --> "http://localhost:8080"
-- ```

-- Developer notes: a Lua module over @std.env and @std.fs
-- (internals/specs/std-dotenv.md).
local env = require("@std.env")
local fs = require("@std.fs")

---@class std.dotenv
local dotenv = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local ESCAPES = { n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\" }

-- Expands $NAME, ${NAME}, ${NAME:-default} and ${NAME-default} in s.
-- `lookup(name)` gives a value or nil. Returns the text, or nil and an
-- error message.
local function expand(s, lookup)
  local out, i = {}, 1
  while true do
    local dollar = s:find("$", i, true)
    if not dollar then
      out[#out + 1] = s:sub(i)
      break
    end
    out[#out + 1] = s:sub(i, dollar - 1)
    local next_ = s:sub(dollar + 1, dollar + 1)
    if next_ == "{" then
      local close = s:find("}", dollar + 2, true)
      if not close then return nil, "unclosed ${" end
      local inner = s:sub(dollar + 2, close - 1)
      local name, op, default = inner:match("^([%a_][%w_]*)(:?%-?)(.*)$")
      if not name or (op == "" and default ~= "") or op == ":" then return nil, "bad expansion ${" .. inner .. "}" end
      local value = lookup(name)
      if op == ":-" and (value == nil or value == "") then value = default end
      if op == "-" and value == nil then value = default end
      out[#out + 1] = value or ""
      i = close + 1
    else
      local name = s:match("^[%a_][%w_]*", dollar + 1)
      if name then
        out[#out + 1] = lookup(name) or ""
        i = dollar + 1 + #name
      else
        out[#out + 1] = "$"
        i = dollar + 1
      end
    end
  end
  return table.concat(out)
end

--- The options of [`parse`].
---@class std.dotenv.parse_options
---@field env? table<string, string> the table `${NAME}` expands from; default: the process environment

--- Parses `.env` text into a table of variables.
---
--- Expansion reads the variables before it in the text, then `opts.env`
--- when it is given, or else the process environment. A later line of the
--- same name wins. To read a file, use [`dotenv.load`].
---
--- # Examples
---
--- ```lua
--- local vars = assert(dotenv.parse('PORT=8080\nURL="http://localhost:${PORT}"\n'))
--- vars.URL --> "http://localhost:8080"
--- ```
---
--- With `opts.env`, expansion reads that table and not the environment:
---
--- ```lua
--- local vars = assert(dotenv.parse("HOME_DIR=${HOME}", { env = { HOME = "/home/ada" } }))
--- vars.HOME_DIR --> "/home/ada"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a line is not `NAME=value`, a quote is not closed or an
---   expansion is malformed. The message names the line.
---
--- ```lua
--- local vars, message, code = dotenv.parse("A=1\njust text\n")
--- code --> "invalid"
--- message --> "dotenv.parse: line 2: expected NAME=value"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
---@param text string the `.env` text; `\r\n` line ends read as `\n`
---@param opts? std.dotenv.parse_options
---@return table<string, string>? vars the variables by name
---@return string? message why it failed, with the line number
---@return string? code `invalid`
function dotenv.parse(text, opts)
  check_string(text, 1, "parse")
  local outside = opts and opts.env
  local vars = {}
  local function lookup(name)
    if vars[name] ~= nil then return vars[name] end
    if outside then return outside[name] end
    return env.get(name)
  end
  local lines = {}
  for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  local n = 1
  local function fail(line, what)
    return nil, ("dotenv.parse: line %d: %s"):format(line, what), "invalid"
  end
  while n <= #lines do
    local line, start = lines[n], n
    n = n + 1
    local body = line:match("^%s*(.-)%s*$")
    if body ~= "" and body:sub(1, 1) ~= "#" then
      body = body:gsub("^export%s+", "")
      local name, rest = body:match("^([^=%s]*)%s*=%s*(.*)$")
      if not name then return fail(start, "expected NAME=value") end
      if not name:match("^[%a_][%w_]*$") then return fail(start, ("invalid name %q"):format(name)) end
      local value
      local quote = rest:sub(1, 1)
      if quote == "'" then
        local close = rest:find("'", 2, true)
        if not close then return fail(start, "unterminated single quote") end
        local after = rest:sub(close + 1)
        if not (after:match("^%s*$") or after:match("^%s+#")) then return fail(start, "text after a closing quote") end
        value = rest:sub(2, close - 1)
      elseif quote == '"' then
        -- Segments: text to expand, and escaped "$" kept literal.
        local segments, parts, text_ = {}, {}, rest:sub(2)
        local function flush()
          segments[#segments + 1] = table.concat(parts)
          parts = {}
        end
        while true do
          local i, closed = 1, nil
          while i <= #text_ do
            local c = text_:sub(i, i)
            if c == "\\" and i < #text_ then
              local e = text_:sub(i + 1, i + 1)
              if e == "$" then
                flush()
                segments[#segments + 1] = { "$" }
              else
                parts[#parts + 1] = ESCAPES[e] or ("\\" .. e)
              end
              i = i + 2
            elseif c == '"' then
              closed = i
              break
            else
              parts[#parts + 1] = c
              i = i + 1
            end
          end
          if closed then
            local after = text_:sub(closed + 1)
            if not (after:match("^%s*$") or after:match("^%s+#")) then return fail(start, "text after a closing quote") end
            break
          end
          if n > #lines then return fail(start, "unterminated double quote") end
          parts[#parts + 1] = "\n"
          text_ = lines[n]
          n = n + 1
        end
        flush()
        local out = {}
        for _, segment in ipairs(segments) do
          if type(segment) == "table" then
            out[#out + 1] = segment[1]
          else
            local expanded, err = expand(segment, lookup)
            if not expanded then return fail(start, err) end
            out[#out + 1] = expanded
          end
        end
        value = table.concat(out)
      else
        local cut = rest:find("%s#")
        local raw = cut and rest:sub(1, cut - 1) or rest
        local expanded, err = expand(raw:match("^(.-)%s*$"), lookup)
        if not expanded then return fail(start, err) end
        value = expanded
      end
      vars[name] = value
    end
  end
  return vars
end

--- The options of [`load`].
---@class std.dotenv.load_options
---@field override? boolean replaces the variables that are already set; default `false`

--- Reads a `.env` file and sets its variables in the environment.
---
--- Parses the file with [`dotenv.parse`] and calls `env.set` for each
--- variable that is not set yet. With `opts.override`, every variable of
--- the file is set. The returned table holds all the variables of the file,
--- also those that were already set.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- # assert(fs.write(".env", "APP_MODE=production\n"))
--- local vars = assert(dotenv.load())
--- vars.APP_MODE --> "production"
--- ```
---
--- With `opts.override`, the file's values replace the ones already set:
---
--- ```lua
--- # local fs = require("@std.fs")
--- # local env = require("@std.env")
--- # assert(fs.write("staging.env", "APP_MODE=staging\n"))
--- assert(dotenv.load("staging.env", { override = true }))
--- env.get("APP_MODE") --> "staging"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the file does not exist.
--- - `invalid`: a line is malformed, as in [`parse`]. The message names the line.
--- - `permission`: the file exists but cannot be read. Other codes of [`fs.read`]
---   come as they are.
---
--- ```lua
--- local vars, message, code = dotenv.load("missing.env")
--- code --> "not_found"
--- ```
---
--- # Raises
---
--- Raises if `path` is not a string.
---
---@param path? string the file to read; `.env` in the working directory when `nil`
---@param opts? std.dotenv.load_options
---@return table<string, string>? vars the variables of the file, by name
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function dotenv.load(path, opts)
  path = path or ".env"
  check_string(path, 1, "load")
  local text, message, code = fs.read(path)
  if not text then return nil, message, code end
  local vars
  vars, message, code = dotenv.parse(text)
  if not vars then return nil, message, code end
  local override = opts and opts.override
  for name, value in pairs(vars) do
    if override or env.get(name) == nil then assert(env.set(name, value)) end
  end
  return vars
end

return dotenv
