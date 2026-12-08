-- The world a build script sees (internals/specs/build-script.md): a
-- whitelist environment (never a blacklist: what is not listed does not
-- exist), its own `require`, an `@std.fs` and an `io` that stay inside the
-- project and record what they read. Used by luna.cmd.build.child.
local fs = require("@std.fs")
local permissions = require("luna.cmd.build.permissions")
local link_below = require("luna.cmd.lib.paths").link_below
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local sandbox = {}

local real_require = require
local real_io = io
local real_tostring = tostring
local real_getmetatable = getmetatable

-- What the script's @std.fs has of the real one: the functions that read
-- (each recorded as an input) and the ones that write.
local READS = { read = "file", lines = "file", exists = "kind", is_file = "kind", is_dir = "kind", list = "list" }
local WRITES = { "write", "mkdir", "remove" }

-- The @std modules that only compute: they touch no file, process,
-- network or clock, and have no randomness. The script may require them
-- and their submodules (never a core or an internal part).
local PURE = {}
for _, name in ipairs({
  "tablex", "iter", "collections", "class", "schema", "math", "pattern", "regex", "text", "fmt", "semver", "shlex",
  "json", "toml", "yaml", "xml", "html", "markdown", "bytes", "encoding", "hash", "int64", "bit", "utf8", "path",
  "compress", "color",
}) do
  PURE[name] = true
end

-- The pure modules that are native with no Lua part: the only ones whose
-- copy comes from the real `require`, by exactly this name.
local NATIVE = { int64 = true, bit = true }

-- Globals that do not exist for the script, and say why when it reaches for one.
local DENIED = {
  "getfenv", "setfenv", "dofile", "loadfile", "module", "newproxy", "collectgarbage", "gcinfo", "debug", "package",
  "arg",
}

local function copy(source, skip)
  local result = {}
  for key, value in pairs(source) do
    if not (skip and skip[key]) then result[key] = value end
  end
  return result
end

-- Park-Miller: the same numbers on every run, exact in doubles.
local function generator()
  local state = 123456789
  local self = {}
  function self.seed(n)
    state = math.floor(tonumber(n) or 1) % 2147483647
    if state == 0 then state = 1 end
  end

  function self.next()
    state = (state * 16807) % 2147483647
    return state / 2147483647
  end

  return self
end

local Refusal = {}
Refusal.__tostring = function(self) return self.text end

local inside = permissions.inside

---The world of one build script's run.
---@param request table the driver's request (root, script, out, env…)
---@param host {record: fun(kind: string, key: string), where: fun(): string, permissions: table, grants: table}
---@param build table the real @std.build, for the script's own chunk
---@return {environment: fun(is_script: boolean): table}
function sandbox.new(request, host, build)
  local self = {}
  -- The project's root and the paths of the host with `/` separators (on Windows `\` is one too).
  local base = permissions.to_slash(request.root)
  local script_dir = (base .. "/" .. request.script):match("^(.*)/[^/]*$")
  local loaded = {}

  -- A refusal: an error object that says where the script was.
  local function refuse(text)
    error(setmetatable({ code = "E1103", message = text, text = host.where() .. ": " .. text }, Refusal), 0)
  end
  local function not_available(name, hint)
    refuse(t("{name} is not available in build.lua, which runs in a sandbox", { name = name }) ..
      (hint and ": " .. hint or ""))
  end

  -- --- paths ---------------------------------------------------------------

  -- Everything the checks use is luna's own and made before the script runs:
  -- the script gets copies of the pure @std modules (below), never the
  -- tables luna's code (@std.fs, @std.archive, @std.http…) calls, and the
  -- paths are normalised here, not by @std.path.
  local cwd = permissions.to_slash(assert(fs.absolute(".")))
  local function realpath(path)
    local real = fs.realpath(path)
    return real and permissions.to_slash(real) or nil
  end

  -- A path as a message names it: absolute, without . and .. (written out
  -- by hand; where a link leads is not shown, and it is not used to open
  -- anything: `canonical` is).
  local function absolute(path)
    path = permissions.to_slash(path)
    return permissions.normalize(permissions.is_absolute(path) and path or cwd .. "/" .. path)
  end

  -- A path the script gives: a string, and one the C functions read whole
  -- (a NUL byte would end it there and not in the checks).
  local function check_path(path, call)
    if type(path) ~= "string" or path:find("%z") then
      refuse(t("{call}: a path is a string with no NUL byte (E1103)", { call = call }))
    end
  end

  -- A path as the system names it, every link resolved. The system walks a
  -- path from its start, and `link/..` is the parent of the link's TARGET,
  -- not of the link: nothing may be taken out of the path (`x/..`) before
  -- the links are followed. So the longest prefix of the path as written
  -- that exists is resolved by the system (`realpath`), and what follows
  -- it, which does not exist (no link can be in it), is joined
  -- lexically: a `..` there pops the name before it.
  -- The directory above `real` (a root is its own parent: `/`, `C:/`).
  local function parent(real)
    if real == "/" or real:match("^%a:/?$") then return real end
    local up = real:match("^(.*)/[^/]*$")
    if up == "" then return "/" end
    if up:match("^%a:$") then return up .. "/" end
    return up
  end

  local function canonical(path)
    path = permissions.to_slash(path)
    local root, rest = permissions.split(permissions.is_absolute(path) and path or cwd .. "/" .. path)
    local parts = {}
    for part in rest:gmatch("[^/]+") do
      if part ~= "." then parts[#parts + 1] = part end
    end
    for count = #parts, 0, -1 do
      local real = realpath(root .. "/" .. table.concat(parts, "/", 1, count))
      if real then
        local tail = {}
        for index = count + 1, #parts do
          if parts[index] ~= ".." then
            tail[#tail + 1] = parts[index]
          elseif #tail > 0 then
            tail[#tail] = nil
          else
            real = parent(real)
          end
        end
        if #tail == 0 then return real end
        return ((real:gsub("/$", ""))) .. "/" .. table.concat(tail, "/")
      end
    end
    return root .. "/" .. table.concat(parts, "/")
  end

  -- What a path is called in an input of the script: as the script wrote it,
  -- unless that has a `..` (the digest of `link/..` is read by the system,
  -- and says the same as the file, but a name that does not hold links is
  -- steadier).
  local function key_of(path)
    path = permissions.to_slash(path)
    if ("/" .. path .. "/"):find("/%.%./") then return canonical(path) end
    return absolute(path)
  end

  local root = realpath(base) or base
  -- build.out: the work directory of the run (modules and files are the
  -- driver's, made through build.module and build.file).
  local out = realpath(request.out .. "/work") or permissions.to_slash(request.out .. "/work")
  -- What the script reads without asking: the project, build.out, and the
  -- files of luna's installation that a compiler reads (its headers and the
  -- runtime's, never the rest of the prefix: it may be a checkout, or a home).
  local readable = { root, out }
  local prefix = request.prefix and permissions.to_slash(request.prefix)
  for _, dir in ipairs({ "/lib/luna", "/lib/clang" }) do
    if prefix then readable[#readable + 1] = realpath(prefix .. dir) or prefix .. dir end
  end
  -- The fetch cache is shared by every project: the script reads the entries
  -- it fetched (by hash), not the others' (host.fetched, tools.fetch).
  local fetched = canonical(request.cache .. "/fetch")

  local function can_read(path)
    for _, dir in ipairs(readable) do
      if inside(path, dir) then return true end
    end
    if inside(path, fetched) then
      local hash = path:sub(#fetched + 2):match("^(%x+)")
      return hash ~= nil and host.fetched[hash] == true and inside(path, fetched .. "/" .. hash)
    end
    return false
  end

  -- Only strictly under build.out.
  local function can_write(path)
    return not permissions.same(path, out) and inside(path, out)
  end

  -- Inside the project and luna's files, or granted (and asked for).
  -- `shown`: the path as the script wrote it, which is what a refusal says
  -- (never where a link leads).
  local function read_check(path, api, shown)
    if can_read(path) then return true end
    return host.permissions.check("read", path, api, shown)
  end
  host.canonical, host.read_check = canonical, read_check

  -- Writing outside build.out is never allowed: it raises (E1103), whatever
  -- the function, and names the path as the script wrote it.
  local function no_write(path)
    refuse(t("writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)",
      { path = permissions.show(absolute(path)), out = out }))
  end

  -- A write never goes through a link: `real` is the path with every link
  -- that exists resolved, so a link left in it is one that leads nowhere
  -- (a dangling one, which opening for writing would create the target of),
  -- and one in build.out, made by a program the script was allowed to run,
  -- may be changed to lead out between this check and the write.
  local function no_link(path, real, call)
    if link_below(out, real:sub(#out + 2)) then
      refuse(t("{call}: {path} is a link, and build.lua does not write through links (E1103)",
        { call = call, path = permissions.show(absolute(path)) }))
    end
  end

  -- --- @std.fs -------------------------------------------------------------

  local wrapped_fs = {}
  for name, kind in pairs(READS) do
    wrapped_fs[name] = function(path, ...)
      check_path(path, "fs." .. name)
      local real = canonical(path)
      local allowed, message = read_check(real, "fs." .. name .. "()", absolute(path))
      if not allowed then return nil, message, "permission" end
      host.record(kind, key_of(path))
      return fs[name](path, ...)
    end
  end
  wrapped_fs.glob = function(pattern, ...)
    check_path(pattern, "fs.glob")
    pattern = permissions.to_slash(pattern)
    -- Where it starts looking: the pattern up to its first wildcard.
    local pattern_root, rest = permissions.split(pattern)
    local parts = {}
    for part in rest:gmatch("[^/]+") do
      if part:find("[%*%?%[{\\]") then break end
      parts[#parts + 1] = part
    end
    local start = pattern_root .. (rest:sub(1, 1) == "/" and "/" or "") .. table.concat(parts, "/")
    local real = canonical(start == "" and "." or start)
    local allowed, message = read_check(real, "fs.glob()", absolute(start == "" and "." or start))
    if not allowed then return nil, message, "permission" end
    host.record("glob", pattern)
    local paths, glob_message, code = fs.glob(pattern, ...)
    if not paths then return nil, glob_message, code end
    -- What a link leads out to is not listed (unless it is granted).
    local kept = {}
    for _, path in ipairs(paths) do
      if permissions.granted(host.grants, "read", canonical(path)) or can_read(canonical(path)) then
        kept[#kept + 1] = path
      end
    end
    return kept
  end
  for _, name in ipairs(WRITES) do
    wrapped_fs[name] = function(path, ...)
      check_path(path, "fs." .. name)
      local real = canonical(path)
      if not can_write(real) then no_write(path) end
      -- (remove takes a link away, it does not go through it)
      if name ~= "remove" then no_link(path, real, "fs." .. name) end
      return fs[name](path, ...)
    end
  end

  -- --- the standard library ----------------------------------------------------

  local random = generator()
  local epoch = tonumber(request.env.SOURCE_DATE_EPOCH) or 0

  -- `string` is the strings' method table: what the script adds to it
  -- (`function string.shout(s) … end`) is a method of every string. The
  -- names luna's own code calls on strings (`find`, `sub`, `gsub`…) stay
  -- the real ones for strings: the script's table has its own copy of them,
  -- which it may replace, and the methods are private to the process.
  local lib_string = copy(string)
  lib_string.dump = function() return not_available("string.dump") end
  local methods = copy(string)
  methods.dump = lib_string.dump
  setmetatable(lib_string, {
    __index = methods,
    __newindex = function(_, name, value)
      if methods[name] == nil then methods[name] = value end
    end,
  })
  real_getmetatable("").__index = methods

  -- tostring and print of a table, function or file give a counter, not an
  -- address: the same text on every run.
  local numbers, count = setmetatable({}, { __mode = "k" }), 0
  local function show(value)
    local text = real_tostring(value)
    local kind = type(value)
    local meta = kind == "table" and real_getmetatable(value)
    local plain = kind == "table" and not (type(meta) == "table" and rawget(meta, "__tostring"))
      or kind == "function" or kind == "thread"
      or (kind == "userdata" and (text:find("^userdata: 0x") or text:find("^file %(0x")))
    if plain then
      if not numbers[value] then
        count = count + 1
        numbers[value] = count
      end
      text = text:gsub("0x%x+", ("0x%08x"):format(numbers[value]), 1)
    end
    return text
  end
  local function say(...)
    local words = {}
    for i = 1, select("#", ...) do words[i] = show((select(i, ...))) end
    real_io.stdout:write(table.concat(words, "\t"), "\n")
  end
  local lib_table, lib_coroutine = copy(table), copy(coroutine)

  local lib_math = copy(math)
  function lib_math.randomseed(n) random.seed(n) end

  -- Lua 5.1's: an empty interval is an error.
  local function whole(value, position)
    local number = tonumber(value)
    if not number then
      error(("bad argument #%d to 'random' (number expected, got %s)"):format(position, type(value)), 3)
    end
    return math.floor(number)
  end

  function lib_math.random(...)
    local given = select("#", ...)
    local r = random.next()
    if given == 0 then return r end
    local m, n = ...
    if given == 1 then m, n = 1, whole(m, 1) else m, n = whole(m, 1), whole(n, 2) end
    if m > n then error(("bad argument #%d to 'random' (interval is empty)"):format(given == 1 and 1 or 2), 2) end
    return m + math.floor(r * (n - m + 1))
  end

  local lib_os = {
    time = function(tbl)
      if tbl == nil then return epoch end
      return os.time(tbl)
    end,
    date = function(format, time) return os.date(format, time or epoch) end,
    clock = function() return 0 end,
    difftime = os.difftime,
  }
  setmetatable(lib_os, {
    __index = function(_, name)
      if name == "getenv" then return not_available("os.getenv", t("use build.env(name)")) end
      return not_available("os." .. permissions.show(name))
    end,
  })

  local function open(path, mode)
    check_path(path, "io.open")
    if mode == nil then mode = "r" end
    if type(mode) ~= "string" then refuse(t("{call}: a mode is a string (E1103)", { call = "io.open" })) end
    local real = canonical(path)
    if mode:find("[wa+]") then
      if not can_write(real) then no_write(path) end
      no_link(path, real, "io.open")
    else
      local allowed, message = read_check(real, "io.open()", absolute(path))
      if not allowed then return nil, message, 13 end
      host.record("file", key_of(path))
    end
    return real_io.open(path, mode)
  end

  local lib_io = {
    write = real_io.write,
    stdout = real_io.stdout,
    stderr = real_io.stderr,
    type = real_io.type,
    open = open,
    lines = function(path)
      local handle, message = open(path, "r")
      if not handle then error(message, 2) end
      handle:close()
      return real_io.lines(path)
    end,
  }
  setmetatable(lib_io, { __index = function(_, name) return not_available("io." .. permissions.show(name)) end })

  -- Only text compiles: Lua 5.1's bytecode is not checked by the VM.
  local function compile(text, name, env)
    if type(text) == "string" and text:byte(1) == 27 then
      refuse(t("bytecode cannot be loaded in build.lua"))
    end
    local chunk, err = loadstring(text, name)
    if chunk then setfenv(chunk, env) end
    return chunk, err
  end

  -- --- modules ---------------------------------------------------------------------

  -- The root-relative chunkname of a file of the project.
  local function chunkname(file)
    return "@" .. (file:sub(1, #base + 1) == base .. "/" and file:sub(#base + 2) or file)
  end

  local make_require

  -- The script's own copy of a pure @std module: its Lua part loaded again,
  -- in an environment whose `require` gives the script's copies of the
  -- others (the native cores stay shared: a script cannot reach one). What
  -- the script changes in a module is its own, never what luna's code (the
  -- sandbox's checks, @std.archive, @std.http.client) uses.
  local copies = {}
  local function pure_name(std)
    local first = std:match("^[^.]+")
    return PURE[first] and not ("." .. std .. "."):find("%.native%.") and not ("." .. std .. "."):find("%.internal%.")
  end
  local function copy_of(std)
    local full = "@std." .. std
    local found = copies[full]
    if found == false then error("the module " .. full .. " requires itself", 0) end
    if found ~= nil then return found end
    copies[full] = false
    local source, name = internal.embedded(full)
    local value
    if source then
      local chunk = assert(loadstring(source, name))
      setfenv(chunk, setmetatable({
        require = function(module)
          local inner = type(module) == "string" and module:match("^@?std%.(.+)$")
          if inner and pure_name(inner) then return copy_of(inner) end
          -- Only what luna registered (the cores, the other @std modules a
          -- module of luna's asks for): the real `require` also searches
          -- the project's files, and is never given a name that is not
          -- already loaded or preloaded.
          if type(module) == "string" then
            local registered = inner and "@std." .. inner or module
            if package.loaded[registered] ~= nil or package.preload[registered] ~= nil then
              return real_require(registered)
            end
          end
          return not_available(tostring(module))
        end,
        tostring = show,
        print = say,
      }, { __index = _G }))
      value = chunk(full)
    elseif NATIVE[std] then
      -- A native module without Lua (int64, bit): a copy of its table.
      value = copy(real_require(full))
    else
      -- Not a module of luna's: never looked for on disk (the real
      -- `require` would run a project's own `@std/…/x.lua`).
      copies[full] = nil
      return not_available(full)
    end
    copies[full] = value
    return value
  end

  ---The environment a chunk runs in: the script's own, or a module's.
  ---@param is_script boolean whether it is build.lua itself
  ---@return table
  function self.environment(is_script)
    local env = {}
    for _, name in ipairs({
      "assert", "error", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget", "rawset", "select",
      "setmetatable", "tonumber", "type", "unpack", "xpcall", "_VERSION",
    }) do
      env[name] = _G[name]
    end
    env._G = env
    env.string, env.table, env.math, env.coroutine = lib_string, lib_table, lib_math, lib_coroutine
    env.tostring, env.print = show, say
    env.os, env.io = lib_os, lib_io
    -- Strings and tables only: the metatable of a string is the copy of
    -- `string`; a file's or another userdata's is luna's.
    env.getmetatable = function(value)
      if type(value) == "string" then return { __index = lib_string } end
      if type(value) == "table" then return getmetatable(value) end
      return nil
    end
    env.loadstring = function(text, name) return compile(text, name, env) end
    env.load = function(source, name)
      if type(source) ~= "function" then error("bad argument #1 to 'load' (function expected)", 2) end
      local pieces = {}
      while true do
        local piece = source()
        if piece == nil or piece == "" then break end
        pieces[#pieces + 1] = piece
        if #pieces == 1 and piece:byte(1) == 27 then break end
      end
      return compile(table.concat(pieces), name or "=(load)", env)
    end
    env.require = make_require(is_script)
    local denied = {}
    for _, name in ipairs(DENIED) do denied[name] = true end
    return setmetatable(env, { __index = function(_, name) if denied[name] then not_available(name) end end })
  end

  function make_require(is_script)
    return function(name)
      if type(name) ~= "string" then error("bad argument #1 to 'require' (string expected)", 2) end
      local std = name:match("^@?std%.(.+)$")
      if std == "build" then
        if is_script then return build end
        error("@std.build exists only in build.lua", 2)
      elseif std == "fs" then
        return wrapped_fs
      elseif std then
        if pure_name(std) then return copy_of(std) end
        return not_available("@std." .. std)
      elseif name:match("^luna%.") or name == "luna" then
        return not_available(name)
      end
      if loaded[name] ~= nil then return loaded[name] end
      local relative = name:gsub("%.", "/")
      local tried = {}
      for _, template in ipairs({ script_dir .. "/?.lua", script_dir .. "/lib/?.lua" }) do
        local file = template:gsub("%?", (relative:gsub("%%", "%%%%")))
        local text
        if fs.is_file(file) then
          -- A link to a module outside the project is a read outside it.
          local allowed, message = read_check(canonical(file), "require()", file)
          if not allowed then
            error(setmetatable({ code = "E1102", message = message, text = host.where() .. ": " .. message }, Refusal), 0)
          end
          text = fs.read(file)
        end
        host.record("file", file)
        if text then
          local chunk, err = compile(text, chunkname(file), self.environment(false))
          if not chunk then error(err, 0) end
          loaded[name] = true
          local value = chunk(name)
          if value ~= nil then loaded[name] = value end
          return loaded[name]
        end
        tried[#tried + 1] = "\n\tno file '" .. file .. "'"
      end
      error(("module '%s' not found:%s"):format(name, table.concat(tried)), 2)
    end
  end

  return self
end

return sandbox
