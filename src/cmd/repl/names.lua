-- The REPL's completion, outside the box (internals/specs/luna-repl.md): what the cursor is in (a name, the
-- fields of a value, a `require` string), the candidates (the box's names, read by the agent without calling a
-- function; @std's modules and the project's, found on disk) and the documentation that gives each one its
-- kind, summary and signature (luna doc's model, built by a child process so the prompt never waits for it).
local fs = require("@std.fs")
local json = require("@std.json")
local highlight = require("luna.cmd.lib.highlight")

local names = {}

local KEYWORDS = {
  "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not",
  "or", "repeat", "return", "then", "true", "until", "while",
}

-- Context -------------------------------------------------------------------------------------------------

---What the cursor is in. `text` is the input and `pos` the byte the cursor is before.
---  `{kind = "require", prefix, start}`: inside the string of a `require`;
---  `{kind = "path", path = {…}, sep, partial, start}`: a name, or the fields (`.`) or methods (`:`) of the value
---  the `path` names (`{}` is the session's own names);
---  nil: nothing to complete (inside a string or a comment, after a call's `)`, an empty name…).
---`start` is the byte where what the completion replaces begins.
---@param text string
---@param pos integer
---@return table? context
function names.context(text, pos)
  local before = text:sub(1, pos - 1)
  local quote, prefix = before:match("require%s*%(?%s*([\"'])([^\"'\n]*)$")
  if quote then return { kind = "require", prefix = prefix, start = pos - #prefix } end
  local tokens = highlight.tokens(before)
  local last = tokens[#tokens]
  -- A string or a comment that ends at the cursor (open, or just closed) holds no names.
  if last and (last[1] == "string" or last[1] == "comment") then return nil end
  local partial = before:match("[%a_][%w_]*$") or before:match("[%w_]*$")
  if partial:find("^%d") then return nil end
  local rest = before:sub(1, #before - #partial)
  local path, sep = {}, nil
  local at = #rest
  local separator = rest:sub(at, at)
  if separator == "." or separator == ":" then
    if rest:sub(at - 1, at) == ".." then return nil end
    sep = separator
    at = at - 1
    while true do
      local word = rest:sub(1, at):match("[%a_][%w_]*$")
      if not word then return nil end
      table.insert(path, 1, word)
      at = at - #word
      local before_word = rest:sub(at, at)
      if before_word == "." or before_word == ":" then
        if rest:sub(at - 1, at) == ".." then break end
        at = at - 1
      else
        break
      end
    end
    -- A path starts at a word that is not itself a field of something we cannot read (`f().x`, `a[1].x`).
    local lead = rest:sub(1, at):match("([%)%]\"'}])%s*$")
    if lead then return nil end
  else
    if partial == "" then return nil end
    if separator:find("[%w_]") then return nil end
  end
  return { kind = "path", path = path, sep = sep, partial = partial, start = pos - #partial }
end

---The call the cursor is inside of: the path of the function (`{"fs", "read"}`) and the index of the argument,
---or nil. Found on the tokens: the innermost `(` still open before the cursor whose callee is a name path.
---@param text string
---@param pos integer
---@return table? call `{path = {…}, argument = integer}`
function names.call(text, pos)
  local before = text:sub(1, pos - 1)
  local stack, tokens = {}, highlight.tokens(before)
  local offset = 1
  local texts = {}
  for _, token in ipairs(tokens) do
    texts[#texts + 1] = { token[1], token[2], offset }
    offset = offset + #token[2]
  end
  for _, token in ipairs(texts) do
    local kind, chunk, at = token[1], token[2], token[3]
    if kind ~= "string" and kind ~= "comment" then
      for i = 1, #chunk do
        local ch = chunk:sub(i, i)
        if ch == "(" or ch == "{" or ch == "[" then
          stack[#stack + 1] = { ch = ch, at = at + i - 1, argument = 1 }
        elseif ch == ")" or ch == "}" or ch == "]" then
          stack[#stack] = nil
        elseif ch == "," and #stack > 0 then
          stack[#stack].argument = stack[#stack].argument + 1
        end
      end
    end
  end
  for i = #stack, 1, -1 do
    local open = stack[i]
    if open.ch == "(" then
      local callee = before:sub(1, open.at - 1)
      local path = {}
      local at = #callee
      while true do
        local word = callee:sub(1, at):match("[%a_][%w_]*$")
        if not word then break end
        table.insert(path, 1, word)
        at = at - #word
        local sep = callee:sub(at, at)
        if (sep == "." or sep == ":") and callee:sub(at - 1, at) ~= ".." then
          at = at - 1
        else
          break
        end
      end
      if #path == 0 or KEYWORDS[path[#path]] then return nil end
      return { path = path, argument = open.argument }
    end
    if open.ch == "{" then return nil end
  end
  return nil
end

-- Modules on disk ----------------------------------------------------------------------------------------

local std_cache

---The modules of @std (`@std.fs`, `@std.http.server`), sorted: from luna's own sources, or the library
---installed with LuaLS. A directory listing; no model is built.
---@return string[] modules
function names.std_modules()
  if std_cache then return std_cache end
  local model = require("luna.cmd.doc.model")
  local list = {}
  local function skip(name) return name == "internal" or name:match("_env$") ~= nil or name == "deps" end
  local source = model.std_source()
  if source then
    for _, name in ipairs(fs.list(source) or {}) do
      local dir = source .. "/" .. name
      if not skip(name) and fs.is_file(dir .. "/" .. name .. ".lua") then
        list[#list + 1] = "@std." .. name
        for _, file in ipairs(fs.list(dir) or {}) do
          local sub = file:match("^(.+)%.lua$")
          if sub and sub ~= name and not skip(sub) and fs.is_file(dir .. "/" .. file) then
            list[#list + 1] = "@std." .. name .. "." .. sub
          end
        end
      end
    end
  else
    local home = require("luna.cmd.lib.luals").home()
    local base = home and home .. "/luna/library/@std"
    for _, name in ipairs(base and fs.list(base) or {}) do
      local file = name:match("^(.+)%.lua$")
      if file and not skip(file) then
        list[#list + 1] = "@std." .. file
      elseif not skip(name) and fs.is_dir(base .. "/" .. name) then
        for _, inner in ipairs(fs.list(base .. "/" .. name) or {}) do
          local sub = inner:match("^(.+)%.lua$")
          if sub and not skip(sub) then list[#list + 1] = "@std." .. name .. "." .. sub end
        end
      end
    end
  end
  table.sort(list)
  std_cache = list
  return list
end

local function scan(dir, prefix, depth, out)
  if depth > 4 or #out >= 2000 then return end
  local entries = fs.list(dir)
  if not entries then return end
  table.sort(entries)
  for _, name in ipairs(entries) do
    local path = dir .. "/" .. name
    local module = name:match("^(.+)%.lua$")
    if module and not module:find("%.") and fs.is_file(path) then
      out[#out + 1] = prefix .. module
    elseif name:sub(1, 1) ~= "." and name ~= "node_modules" and fs.is_dir(path) then
      scan(path, prefix .. name .. ".", depth + 1, out)
    end
  end
end

---The modules `package.path` finds (`greet`, `util.text`), sorted: its `?.lua` templates' directories, read
---(no deeper than four levels, 2000 modules). The project's entry directory, its `lib/` and `.luna/deps`.
---@param path string a package.path
---@return string[] modules
function names.project_modules(path)
  local out, seen = {}, {}
  for template in path:gmatch("[^;]+") do
    local dir = template:match("^(.*)/%?%.lua$")
    if dir and dir ~= "" and not seen[dir] then
      seen[dir] = true
      scan(dir, "", 1, out)
    end
  end
  table.sort(out)
  local unique, last = {}, nil
  for _, name in ipairs(out) do
    if name ~= last then unique[#unique + 1] = name end
    last = name
  end
  return unique
end

-- Candidates ---------------------------------------------------------------------------------------------

local function starts(text, prefix)
  return text:sub(1, #prefix) == prefix
end

-- The key under which the documentation of a module string is kept.
local function doc_key(name)
  if starts(name, "std.") then return "@" .. name end
  return name
end

---The modules a `require` string can name that start with `prefix`.
---@param prefix string
---@param extra? string[] more modules (the build script's)
---@return {name: string, kind: string, summary?: string}[] items
function names.require_items(prefix, extra)
  local items, seen = {}, {}
  local function add(name)
    if starts(name, prefix) and not seen[name] then
      seen[name] = true
      items[#items + 1] = { name = name, kind = "module" }
    end
  end
  for _, name in ipairs(names.std_modules()) do
    add(name)
    if starts(prefix, "std") then add((name:gsub("^@", ""))) end
  end
  for _, name in ipairs(names.project_modules(package.path)) do add(name) end
  for _, name in ipairs(extra or {}) do add(name) end
  table.sort(items, function(a, b) return a.name < b.name end)
  return items
end

---The longest text every name starts with.
---@param items {name: string}[]
---@return string prefix
function names.common(items)
  if #items == 0 then return "" end
  local first = items[1].name
  local length = #first
  for i = 2, #items do
    local other = items[i].name
    local n = 0
    while n < length and first:byte(n + 1) == other:byte(n + 1) do n = n + 1 end
    length = n
  end
  -- A character of UTF-8 is never cut in two.
  while length > 0 and first:byte(length + 1) and first:byte(length + 1) >= 0x80 and first:byte(length + 1) < 0xC0 do
    length = length - 1
  end
  return first:sub(1, length)
end

---The candidates for the cursor. `env` is `{api, docs?, extra?}`: the agent's functions (`names`, `qualify`),
---the documentation (`docs:get(key)`) and the modules the build script generated.
---Returns `{start, partial, items}`: each item `{name, kind, summary?, sig?}` sorted, `start` the byte of the
---text the choice replaces. nil when the cursor is in nothing to complete.
---@param text string
---@param pos integer
---@param env table
---@return table? result
function names.complete(text, pos, env)
  local context = names.context(text, pos)
  if not context then return nil end
  local docs = env.docs
  local items
  if context.kind == "require" then
    items = names.require_items(context.prefix, env.extra)
    for _, item in ipairs(items) do
      local entry = docs and docs:get(doc_key(item.name))
      if entry then item.summary = entry.summary end
    end
    return { start = context.start, partial = context.prefix, items = items }
  end
  local found = env.api.names(context.path) or {}
  local owner = #context.path > 0 and env.api.qualify(context.path) or nil
  items = {}
  for _, item in ipairs(found) do
    if starts(item.name, context.partial) and (context.sep ~= ":" or item.kind == "function") then
      local entry = owner and docs and docs:get(owner .. "." .. item.name)
      items[#items + 1] = {
        name = item.name,
        kind = entry and entry.kind or item.kind,
        summary = entry and entry.summary,
        sig = entry and entry.sig,
      }
    end
  end
  if #context.path == 0 then
    local present = {}
    for _, item in ipairs(items) do present[item.name] = true end
    for _, word in ipairs(KEYWORDS) do
      if starts(word, context.partial) and not present[word] then items[#items + 1] = { name = word, kind = "keyword" } end
    end
    table.sort(items, function(a, b) return a.name < b.name end)
  end
  return { start = context.start, partial = context.partial, items = items }
end

---The documentation of the function the cursor is inside of: `{key, sig, summary, argument}` or nil.
---@param text string
---@param pos integer
---@param env table
---@return table? hint
function names.hint(text, pos, env)
  local docs = env.docs
  if not docs then return nil end
  local call = names.call(text, pos)
  if not call then return nil end
  local key = env.api.qualify(call.path)
  local entry = key and docs:get(key)
  if not entry or not entry.sig then return nil end
  return { key = key, sig = entry.sig, summary = entry.summary, argument = call.argument }
end

-- Documentation --------------------------------------------------------------------------------------------

-- A function's parameters as the hint shows them: `(path, opts?)`.
local function params_of(item)
  local signature = item.signature
  if not signature then return nil end
  local list = {}
  for _, param in ipairs(signature.params or {}) do
    list[#list + 1] = param.name .. (param.optional and "?" or "")
  end
  return "(" .. table.concat(list, ", ") .. ")"
end

---The index of a luna doc model: every module, item and type by the name it is documented by,
---`{kind, summary, sig}` (`sig` for functions: their parameters). Small and plain, so a child process hands it
---over as JSON.
---@param m table a luna doc model
---@return table<string, {kind: string, summary: string?, sig: string?}> index
function names.index(m)
  local index = {}
  local function put(key, kind, summary, sig)
    if key and index[key] == nil then index[key] = { kind = kind, summary = summary, sig = sig } end
  end
  local function item(it)
    put(it.path, it.kind, it.summary, it.kind == "function" and params_of(it) or nil)
  end
  for _, mod in ipairs(m.modules or {}) do
    put(mod.name, "module", mod.summary)
    for _, list in ipairs({ mod.functions or {}, mod.values or {} }) do
      for _, it in ipairs(list) do item(it) end
    end
  end
  for _, ty in ipairs(m.types or {}) do
    put(ty.name, "type", ty.summary)
    for _, list in ipairs({ ty.fields or {}, ty.methods or {} }) do
      for _, it in ipairs(list) do item(it) end
    end
  end
  return index
end

---What the child process of the documentation prints: the JSON of the index of `kind`'s model (`std`, or
---`project` for the current directory). Empty when the model cannot be built.
---@param kind string
---@return string json
function names.child(kind)
  local model = require("luna.cmd.doc.model")
  local m
  if kind == "std" then
    m = model.std()
  else
    local config = require("luna.cmd.lib.config")
    local root = config.find(".")
    local project = root and config.load(root)
    m = model.build({ project = project, dir = ".", language = require("luna.cmd.lib.i18n").language })
  end
  return m and json.encode(names.index(m)) or "{}"
end

local Docs = {}
Docs.__index = Docs

---The documentation the REPL shows: each kind of model (`std`, `project`) is an index built by a child
---process (`luna -e` over `names.child`) that writes it to a file; nothing here ever waits for one unless
---`wait` is called. `opts.spawn(kind, out)` starts the child (default: luna itself) and returns its handle
---with `running()` and `kill()`.
---@param opts? {spawn?: function, dir?: string}
---@return table docs
function names.docs(opts)
  opts = opts or {}
  return setmetatable({ spawn = opts.spawn, dir = opts.dir, state = {}, index = {} }, Docs)
end

-- Starts the child for `kind` unless it was started already.
function Docs:start(kind)
  if self.state[kind] then return end
  local process = require("@std.process")
  if not self.dir then self.dir = assert(fs.temp_dir({ prefix = "luna-repl-docs-" })) end
  local out = self.dir .. "/" .. kind .. ".json"
  local child
  if self.spawn then
    child = self.spawn(kind, out)
  else
    local internal = require("luna.internal")
    local code = 'local ok, text = pcall(require("luna.cmd.repl.names").child, arg[1]); '
      .. "require('@std.fs').write(arg[2], ok and text or '{}', {atomic = true})"
    child = process.spawn({ internal.self_exe(), "-e", code, kind, out }, {
      stdin = "null", stdout = "null", stderr = "null",
    })
  end
  self.state[kind] = { child = child, out = out, done = child == nil }
end

-- Reads the finished children. True when an index appeared since the last call.
function Docs:poll()
  local changed = false
  for kind, state in pairs(self.state) do
    if not state.done and not (state.child and state.child:running()) then
      state.done = true
      local text = fs.read(state.out)
      local decoded = text and json.decode(text)
      if type(decoded) == "table" then
        self.index[kind] = decoded
        changed = true
      end
    end
  end
  return changed
end

---Whether a child is still working.
---@return boolean
function Docs:pending()
  for _, state in pairs(self.state) do
    if not state.done then return true end
  end
  return false
end

---Starts `kind` if need be and waits for it, up to `timeout` seconds (60). True when its index is there.
---@param kind string
---@param timeout? number
---@return boolean ready
function Docs:wait(kind, timeout)
  self:start(kind)
  local time = require("@std.time")
  local deadline = time.monotonic() + (timeout or 60)
  while true do
    self:poll()
    local state = self.state[kind]
    if self.index[kind] or state.done then return self.index[kind] ~= nil end
    if time.monotonic() > deadline then return false end
    time.sleep(0.02)
  end
end

---The entry of a documented name (`@std.fs.read`, `greet.hello`): `{kind, summary?, sig?}`, or nil. The
---aliases `std.fs.read` and `fs.read` are the same as `@std.fs.read`.
---@param key string
---@return table? entry
function Docs:get(key)
  for _, kind in ipairs({ "project", "std" }) do
    local index = self.index[kind]
    local entry = index and (index[key] or (starts(key, "std.") and index["@" .. key]))
    if entry then return entry end
  end
  return nil
end

---Stops the children and removes the files.
function Docs:close()
  for _, state in pairs(self.state) do
    if not state.done and state.child then
      state.child:kill()
      state.child:wait(1)
    end
  end
  if self.dir then
    local _ = fs.remove(self.dir, { recursive = true })
    self.dir = nil
  end
end

return names
