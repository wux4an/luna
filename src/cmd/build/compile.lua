-- C and C++ for build.lua (internals/specs/build-script.md): `build.cc`,
-- `build.archive`, `build.native` and `build.executable`, made with luna's
-- own compiler (`luna cc`, `luna c++`, `luna ar` as child processes of the
-- script's process, never a program of the host). Objects are cached by
-- content in luna's cache; what a source includes becomes an input of the
-- script, so a changed header reruns it.
local fs = require("@std.fs")
local process = require("@std.process")
local runtime = require("luna.cmd.build.runtime")
local specs = require("luna.cmd.build.spec")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local compile = {}

-- The names of the Lua libraries luaL_openlibs makes: a native module with one
-- of them would be silently ignored.
local LUA_LIBRARIES = {}
for _, name in ipairs({ "os", "string", "io", "table", "math", "package", "debug", "coroutine", "base", "_G" }) do
  LUA_LIBRARIES[name] = true
end

-- Exact flags that are safe as they are.
local EXACT = {}
for _, flag in ipairs({
  "-pthread", "-pipe", "-w", "-pedantic", "-pedantic-errors", "-ansi", "-nostdinc", "-nostdinc++", "-nostdlib",
  "-nostartfiles", "-nodefaultlibs", "-static", "-s",
}) do
  EXACT[flag] = true
end

-- What a link may ask of the linker: nothing with a file in it.
local SAFE_LINK = {}
for _, flag in ipairs({
  "-Wl,--gc-sections", "-Wl,--no-gc-sections", "-Wl,--as-needed", "-Wl,--no-as-needed", "-Wl,-s", "-Wl,--strip-all",
  "-Wl,--strip-debug", "-Wl,-z,relro", "-Wl,-z,now", "-Wl,-z,noexecstack", "-Wl,--build-id=none", "-Wl,-O1",
}) do
  SAFE_LINK[flag] = true
end

-- -f flags that take no value: code generation and language options, never
-- a file. Anything else with -f is refused: a list of what may be is safe,
-- a list of what may not be missed `-fproc-stat-report=<file>`. A
-- `-fno-<name>` of any of them is allowed too.
local F_PLAIN = {}
for _, name in ipairs({
  "pic", "PIC", "pie", "PIE", "function-sections", "data-sections", "strict-aliasing", "wrapv", "exceptions",
  "cxx-exceptions", "rtti", "omit-frame-pointer", "builtin", "common", "stack-protector", "stack-protector-all",
  "stack-protector-strong", "stack-clash-protection", "unwind-tables", "asynchronous-unwind-tables", "plt",
  "semantic-interposition", "delete-null-pointer-checks", "strict-overflow", "math-errno", "signed-char",
  "unsigned-char", "short-enums", "short-wchar", "ident", "color-diagnostics", "inline-functions", "inline",
  "unroll-loops", "vectorize", "slp-vectorize", "trapv", "fast-math", "signed-zeros", "trapping-math",
  "visibility-inlines-hidden", "freestanding", "ms-extensions", "gnu-keywords", "zero-initialized-in-bss",
  "diagnostics-show-option", "cf-protection", "lto", "merge-all-constants", "keep-inline-dllexport",
}) do
  F_PLAIN[name] = true
end

-- -f flags with a value, and the form the value takes.
local F_VALUED = {
  visibility = "^%a+$",
  ["cf-protection"] = "^%a+$",
  ["trivial-auto-var-init"] = "^[%a-]+$",
  sanitize = "^[%a,_-]+$",
  ["no-sanitize"] = "^[%a,_-]+$",
  ["max-errors"] = "^%d+$",
  ["error-limit"] = "^%d+$",
  ["template-depth"] = "^%d+$",
  ["constexpr-depth"] = "^%d+$",
  ["stack-protector-buffer-size"] = "^%d+$",
}

-- -m names that read a file or link code, whatever the form.
local M_FORBIDDEN = { "file", "bitcode", "link", "llvm", "path", "dir", "list", "plugin" }

-- -g flags: the level, the DWARF version, the debugger, a few words.
local G_WORDS = {}
for _, word in ipairs({ "-g", "-gline-tables-only", "-gline-directives-only", "-gz", "-gcolumn-info",
  "-gno-column-info", "-gstrict-dwarf", "-gno-strict-dwarf" }) do
  G_WORDS[word] = true
end

-- Make's rule for a source: "target: dep dep \" lines -> the deps. The target
-- is the one luna gave with -MT (a word with no colon or space), so the
-- first ": " ends it. A space in a name is `\ `, a `#` is `\#` and a `$` is `$$`.
local TARGET = "luna-target"
local function dependencies(text)
  text = text:gsub("\\\n", " ")
  local start = text:find(TARGET .. ":", 1, true)
  local deps = {}
  if start ~= 1 then return deps end
  local current, i, rest = nil, 1, text:sub(#TARGET + 2)
  while i <= #rest do
    local char = rest:sub(i, i)
    if char:match("%s") then
      if current then deps[#deps + 1], current = current, nil end
    elseif char == "\\" and rest:sub(i + 1, i + 1):match("[ #\\]") then
      current = (current or "") .. rest:sub(i + 1, i + 1)
      i = i + 1
    elseif char == "$" and rest:sub(i + 1, i + 1) == "$" then
      current = (current or "") .. "$"
      i = i + 1
    else
      current = (current or "") .. char
    end
    i = i + 1
  end
  if current then deps[#deps + 1] = current end
  return deps
end

---The flags a script may pass to the compiler or the linker: the ones that
---cannot read or write a file (no -o, -M*, -I, -L, -include, @file,
----Xclang, -Xlinker, --sysroot, -B, plugins, profiles, prefix maps), each
---matched whole against a list or a pattern, never by what it does not
---contain. The rest is `includes`, `defines`, `std` and `libraries`.
---@param flag any
---@param linking boolean whether it is for a link
---@return boolean ok
local function allowed_flag(flag, linking)
  if type(flag) ~= "string" or flag:sub(1, 1) ~= "-" or flag:find("[%c@%s]") then return false end
  if linking and flag:sub(1, 4) == "-Wl," then return SAFE_LINK[flag] == true end
  if EXACT[flag] or G_WORDS[flag] then return true end
  if flag:match("^%-D[%a_][%w_]*$") or flag:match("^%-D[%a_][%w_]*=.*$") or flag:match("^%-U[%a_][%w_]*$") then
    return true
  end
  if flag:match("^%-std=[%w+:]+$") or flag:match("^%-O%w*$") then return true end
  if flag:match("^%-g%d$") or flag:match("^%-gdwarf%-?%d$") or flag:match("^%-ggdb%d?$") then return true end
  if flag:find("/", 1, true) or flag:find("..", 1, true) then return false end
  -- -W<warning>, -W<warning>=<words>: never -Wl, -Wa, -Wp, (a comma).
  if flag:match("^%-W%a[%w_+-]*$") or flag:match("^%-W%a[%w_+-]*=[%w_,+-]+$") then return true end
  local m = flag:match("^%-m(%a[%w_.+-]*)$") or flag:match("^%-m(%a[%w_+-]*)=[%w_.,+-]+$")
  if m then
    for _, bad in ipairs(M_FORBIDDEN) do
      if m:find(bad, 1, true) then return false end
    end
    return true
  end
  local name, value = flag:match("^%-f([%w_+-]+)=(.*)$")
  if name then return F_VALUED[name] ~= nil and value:match(F_VALUED[name]) ~= nil end
  name = flag:match("^%-f([%w_+-]+)$")
  if name then return F_PLAIN[name] == true or (name:match("^no%-(.+)$") ~= nil and F_PLAIN[name:sub(4)] == true) end
  return false
end

local function is_cxx(source)
  return source:match("%.cc$") or source:match("%.cpp$") or source:match("%.cxx$") or source:match("%.C$")
end

-- A source is C or C++: an assembly source (or a header, or anything the
-- driver would take for one) reads files with .include and .incbin.
local function is_source(source)
  return source:match("%.c$") ~= nil or is_cxx(source) ~= nil
end

-- Directives of the assembler that read a file, or make other directives (a
-- macro or a repetition can spell `.incbin` from pieces). The assembler
-- reads inline assembly after the compiler, and a file it includes is not in
-- the dependency list (-MD), so a source is refused when its preprocessed
-- text, the way C reads it, has one of them at the start of a statement. The
-- text is looked at as text, not as tokens: every escape is decoded
-- (`"\\056incbin"`, `"\\x2e"`), adjacent string literals are joined
-- (`".inc" "bin"`) and the case is dropped, and whatever stands before the
-- directive (a quote, a parenthesis, a line break, a colon, `;`, a blank, the
-- end of a comment) makes it one; a different reading of the quotes cannot
-- hide it. Not refused: `x.include` (a member), `.include = 1` (a field of
-- an initializer). Refused though harmless: a string that holds `.include`
-- after a blank.
local ASM_DIRECTIVES = { ".incbin", ".include", ".macro", ".altmacro", ".rept", ".rep", ".irp", ".irpc" }
local C_ESCAPES = {
  n = "\n", t = "\t", r = "\r", a = "\a", b = "\b", f = "\f", v = "\v", e = "\27",
}

---The text of a C source with its escapes decoded and its adjacent string
---literals joined: what the compiler passes on as inline assembly, and a
---little more.
---@param text string the preprocessed source
---@return string
local function decoded(text)
  -- the line markers (# 12 "file.c" 1) the preprocessor puts between tokens
  text = ("\n" .. text):gsub('\n# %d+ "[^"\n]*"[^\n]*', "")
  text = text:gsub("\\\r?\n", "")
  for _, junction in ipairs({ '"%s*"', '"%s*u8"', '"%s*[uUL]"' }) do text = text:gsub(junction, "") end
  local out, i = {}, 1
  while true do
    local at = text:find("\\", i, true)
    if not at then
      out[#out + 1] = text:sub(i)
      break
    end
    out[#out + 1] = text:sub(i, at - 1)
    local char = text:sub(at + 1, at + 1)
    local octal = text:match("^[0-7][0-7]?[0-7]?", at + 1)
    local hex = char == "x" and text:match("^%x+", at + 2)
    local count = (char == "u" and 4) or (char == "U" and 8) or nil
    local code = count and text:match("^" .. ("%x"):rep(count), at + 2)
    if octal then
      out[#out + 1] = string.char(tonumber(octal, 8) % 256)
      i = at + 1 + #octal
    elseif hex then
      out[#out + 1] = string.char(tonumber(hex:sub(-2), 16))
      i = at + 2 + #hex
    elseif code then
      local point = tonumber(code, 16)
      out[#out + 1] = point < 128 and string.char(point) or "?"
      i = at + 2 + count
    else
      out[#out + 1] = C_ESCAPES[char] or char
      i = at + 2
    end
  end
  return table.concat(out)
end

---The directive of a preprocessed source that may read a file, if any.
---@param text string
---@return string? directive
local function assembler_reads(text)
  text = decoded(text):lower()
  for _, name in ipairs(ASM_DIRECTIVES) do
    local from = 1
    while true do
      local at = text:find(name, from, true)
      if not at then break end
      local before = at == 1 and "\n" or text:sub(at - 1, at - 1)
      local after = text:match("^%s*(.)", at + #name)
      -- (a name that goes on, `.replace` for `.rep`, is another word to the assembler)
      local goes_on = text:sub(at + #name, at + #name):match("[%w_$.]") ~= nil
      if before:match("[%s;:/\"({]") and after ~= "=" and not goes_on then return name end
      from = at + 1
    end
  end
end

---The calls of `build.cc` and its companions for one run.
---@param request table the request of the run (luna.cmd.build.script)
---@param host {where: fun(): string, record: fun(kind: string, key: string), permissions: table, names: table, natives: table[]}
---@return table api cc, archive, native, executable, cleanup
function compile.new(request, host)
  local api = {}
  local symbols = {} -- luaopen_<symbol> -> the native module that has it
  local made = {} -- path -> { cxx = bool }: what this script built
  local tmp = ("%s/tmp/%d-script"):format(request.cache, internal.pid())
  local run_env = { LUNA_LANG = os.getenv("LUNA_LANG") }

  -- What an object depends on is the compiler's backend, not luna's file: a
  -- luna rebuilt from the same backend (every change of its Lua or C
  -- frontend, a bootstrap generation) compiles the same objects, so its
  -- cache stays. The backend is named by Clang's version line.
  local backend_id
  local function backend()
    if not backend_id then
      local result = process.run({ internal.self_exe(), "cc", "--version" },
        { clear_env = true, env = run_env, stdin = "null" })
      backend_id = result and result.ok and result.stdout:match("^[^\n]*") or "?"
    end
    return backend_id
  end

  local function wrong(text)
    error(("%s: %s"):format(host.where(), text), 0)
  end

  local function strings(call, spec, field, required)
    local list = spec[field]
    if list == nil and not required then return {} end
    if type(list) ~= "table" or list == specs.INVALID then
      wrong(t("{call}: {field} is a list of strings", { call = call, field = field }))
    end
    return list
  end

  -- Runs `luna <argv>` for each job, at most `request.jobs` at a time, in the
  -- project's root. -> nil, or the index of the job that failed.
  local function run_all(list)
    local running, next_job, failed = {}, 1, nil
    local function wait_oldest()
      local job = table.remove(running, 1)
      local result = job.child:wait()
      if not (result and result.ok) and not failed then failed = job.index end
    end
    while next_job <= #list or #running > 0 do
      if not failed and next_job <= #list and #running < math.max(1, request.jobs) then
        local cmd = { internal.self_exe() }
        for _, word in ipairs(list[next_job]) do cmd[#cmd + 1] = word end
        local child = assert(process.spawn(cmd, {
          cwd = request.root,
          clear_env = true,
          env = run_env,
          stdin = "null",
          stdout = "inherit",
          stderr = "inherit",
        }))
        running[#running + 1] = { child = child, index = next_job }
        next_job = next_job + 1
      elseif #running > 0 then
        wait_oldest()
      else
        break
      end
    end
    return failed
  end

  -- A source the script wrote in build.out (its work directory): the only
  -- absolute path a source may be. -> the path, or nil
  local function out_source(source)
    local work = request.out .. "/work/"
    if source:sub(1, #work) ~= work then return nil end
    local ok = require("luna.cmd.build.child").valid_path(source:sub(#work + 1))
    return ok and source or nil
  end

  -- The key of an object does not hold where luna is installed or where the
  -- project is: the prefix maps make the objects the same (decision 17), so
  -- the same sources compiled by another checkout's luna are a hit.
  local function neutral(text)
    local places = { { request.prefix, "<prefix>" }, { request.root, "<root>" } }
    table.sort(places, function(a, b) return #a[1] > #b[1] end)
    for _, place in ipairs(places) do
      local from, out, at = 1, {}, 1
      while true do
        local found = text:find(place[1], from, true)
        if not found then break end
        out[#out + 1] = text:sub(at, found - 1) .. place[2]
        at = found + #place[1]
        from = at
      end
      out[#out + 1] = text:sub(at)
      text = table.concat(out)
    end
    return text
  end

  local function triple_of(spec)
    local triple = spec.host and request.host.triple or request.target.triple
    local bundle = request.prefix .. "/lib/luna/targets/" .. triple
    if not fs.exists(bundle .. "/luna.cfg") then
      wrong(t("target not installed: {triple} (missing {path})", { triple = triple, path = bundle }))
    end
    return triple, bundle
  end

  -- __DATE__, __TIME__ and __TIMESTAMP__ are SOURCE_DATE_EPOCH's (or the
  -- epoch's: 1970-01-01), never the clock: the same sources give the same
  -- objects (internals/specs/build-script.md, decision 29).
  local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
  local DAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
  local function date_flags()
    local when = os.date("!*t", math.floor(tonumber(request.env.SOURCE_DATE_EPOCH) or 0))
    local date = ("%s %2d %d"):format(MONTHS[when.month], when.day, when.year)
    local time = ("%02d:%02d:%02d"):format(when.hour, when.min, when.sec)
    return {
      "-Wno-builtin-macro-redefined",
      ('-D__DATE__="%s"'):format(date),
      ('-D__TIME__="%s"'):format(time),
      ('-D__TIMESTAMP__="%s %s %s"'):format(DAYS[when.wday], date, time),
    }
  end

  local function object_flags(triple)
    return {
      "--target=" .. triple,
      -- Reproducible: neither the project's path nor luna's reaches an object.
      "-fdebug-compilation-dir=.",
      "-ffile-prefix-map=" .. request.prefix .. "=luna",
      "-ffile-prefix-map=" .. request.root .. "=.",
    }
  end

  -- A flag, or a read, that build.lua may not have: E1103 (a permission,
  -- E1102, when it can be granted).
  local function refused(code, message)
    error({ code = code, message = message, text = host.where() .. ": " .. message }, 0)
  end

  local function check_flags(call, flags, linking)
    for _, flag in ipairs(flags) do
      if not allowed_flag(flag, linking) then
        refused("E1103",
          t("{call}: the flag {flag} is not allowed (E1103): it could read or write a file",
            { call = call, flag = require("luna.cmd.build.permissions").show(flag) }))
      end
    end
  end

  local function failure(message)
    error({ code = "E1106", message = message, text = host.where() .. ": " .. message }, 0)
  end

  ---Compiles C and C++ sources for the target (or the host); returns the objects.
  ---@param spec table
  ---@return string[] objects
  function api.cc(input)
    local spec = specs.take(input, {
      sources = "list", includes = "list", defines = "list", flags = "list", std = "scalar", host = "scalar",
    })
    if not spec then wrong(t("build.cc needs a table, as { sources = { \"c/a.c\" } }")) end
    local sources = strings("build.cc", spec, "sources", true)
    if #sources == 0 then wrong(t("build.cc needs a table, as { sources = { \"c/a.c\" } }")) end
    local child = require("luna.cmd.build.child")
    local args = {}
    local triple, bundle = triple_of(spec)
    for _, flag in ipairs(object_flags(triple)) do args[#args + 1] = flag end
    for _, flag in ipairs(date_flags()) do args[#args + 1] = flag end
    local include_out = false
    for _, dir in ipairs(strings("build.cc", spec, "includes")) do
      -- build.out, the script's own work directory, may be an include: what the script wrote there
      -- (a generated header) follows from the inputs it read, like a source written there.
      if dir == request.out .. "/work" then
        include_out = true
      elseif dir ~= "." then
        local ok, problem = child.valid_path(dir)
        if not ok then wrong(problem) end
      end
      args[#args + 1] = "-I" .. dir
    end
    -- Lua's headers (5.1, luna's) come last: a source with Lua headers of its
    -- own (LuaLS's 5.5) finds its own first.
    args[#args + 1] = "-I" .. request.prefix .. "/lib/luna/runtime"
    for _, define in ipairs(strings("build.cc", spec, "defines")) do
      if not define:match("^[%a_][%w_]*$") and not define:match("^[%a_][%w_]*=") then
        wrong(t("invalid define '{define}'", { define = require("luna.cmd.build.permissions").show(define) }))
      end
      args[#args + 1] = "-D" .. define
    end
    if spec.std ~= nil then
      if type(spec.std) ~= "string" or not spec.std:match("^[%w+:]+$") then
        wrong(t("build.cc: std is a name, as c11 or c++20"))
      end
      args[#args + 1] = "-std=" .. spec.std
    end
    local flags = strings("build.cc", spec, "flags")
    check_flags("build.cc", flags, false)
    for _, flag in ipairs(flags) do args[#args + 1] = flag end
    for _, flag in ipairs(runtime.CFLAGS[request.mode]) do args[#args + 1] = flag end

    assert(fs.mkdir(tmp, { parents = true }))
    local lists = { pre = {}, final = {} }
    local generated_at = {}
    local keys, objects, cxx = {}, {}, {}
    for i, source in ipairs(sources) do
      local generated = type(source) == "string" and out_source(source)
      local ok, problem = true, nil
      if not generated then ok, problem = child.valid_path(source) end
      if not ok then wrong(problem) end
      if not is_source(source) then
        refused("E1103",
          t("{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)",
            { call = "build.cc", path = require("luna.cmd.build.permissions").show(source) }))
      end
      if not fs.is_file(generated and source or request.root .. "/" .. source) then
        wrong(t("no such source: {path}", { path = require("luna.cmd.build.permissions").show(source) }))
      end
      -- A source named -x.c is a file, not a flag (the driver passes `--` on
      -- to nobody: cc1 would read it as a flag), so it is written ./-x.c.
      local argument = source:sub(1, 1) == "-" and "./" .. source or source
      cxx[i] = is_cxx(source) and true or false
      local command = cxx[i] and "c++" or "cc"
      local job = { command }
      for _, word in ipairs(args) do job[#job + 1] = word end
      lists.pre[i] = { unpack(job) }
      generated_at[i] = generated
      -- (not in the key: the name of the work directory alternates)
      if generated or include_out then
        lists.pre[i][#lists.pre[i] + 1] = "-ffile-prefix-map=" ..
          request.out .. "=build.out"
      end
      for _, word in ipairs({
        "-E", "-MD", "-MF", ("%s/%d.d"):format(tmp, i), "-MT", TARGET, "-o", ("%s/%d.i"):format(tmp, i), argument,
      }) do
        table.insert(lists.pre[i], word)
      end
      lists.final[i] = job
    end
    local failed = run_all(lists.pre)
    if failed then
      failure(t("compiling {what} failed: {file} (see the error above)",
        { what = "build.cc()", file = sources[failed] }))
    end

    local cache = request.cache .. "/build-cc"
    local missing = {}
    for i, source in ipairs(sources) do
      -- What the source includes is an input of the script (a source the
      -- script wrote itself is not: it follows from the inputs it read).
      if not generated_at[i] then host.record("file", request.root .. "/" .. source) end
      -- Every file the compiler read, the source and a link's target
      -- included, is one the script could read.
      local deps = dependencies(fs.read(("%s/%d.d"):format(tmp, i)) or "")
      deps[#deps + 1] = source
      for _, dep in ipairs(deps) do
        local absolute = dep:sub(1, 1) == "/" and dep or request.root .. "/" .. dep
        local allowed, message = host.read_check(host.canonical(absolute), "build.cc()", absolute)
        if not allowed then refused("E1102", message) end
        if absolute:sub(1, #request.prefix + 1) ~= request.prefix .. "/" and fs.is_file(absolute)
          and absolute:sub(1, #request.out + 1) ~= request.out .. "/" then
          host.record("file", absolute)
        end
      end
      local text = fs.read(("%s/%d.i"):format(tmp, i)) or ""
      local directive = assembler_reads(text)
      -- The work directory alternates between two names (decision 33): the
      -- key must not hold which.
      local words = table.concat(lists.final[i], " ")
      if generated_at[i] or include_out then
        text = text:gsub(request.out:gsub("%p", "%%%0"), "build.out")
        words = words:gsub(request.out:gsub("%p", "%%%0"), "build.out")
      end
      if directive then
        refused("E1103",
          t("{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)",
            { call = "build.cc", path = require("luna.cmd.build.permissions").show(source), directive = directive }))
      end
      local key = internal.sha256(table.concat({
        "luna-cc-2", backend(), triple, fs.read(bundle .. "/luna.cfg") or "", fs.read(bundle .. "/.packages") or "",
        neutral(words), neutral(text),
      }, "\0")):sub(1, 32)
      keys[i] = key
      objects[i] = ("%s/%s.o"):format(cache, key)
      if not fs.exists(objects[i]) then
        local function with(words)
          local job = { unpack(lists.final[i]) }
          if generated_at[i] or include_out then job[#job + 1] = "-ffile-prefix-map=" .. request.out .. "=build.out" end
          for _, word in ipairs(words) do job[#job + 1] = word end
          return job
        end
        missing[#missing + 1] = {
          i = i,
          job = with({ "-c", "-o", ("%s/%d.o"):format(tmp, i), source:sub(1, 1) == "-" and "./" .. source or source }),
        }
      end
    end
    local compiles = {}
    for n, item in ipairs(missing) do compiles[n] = item.job end
    failed = run_all(compiles)
    if failed then
      failure(t("compiling {what} failed: {file} (see the error above)", {
        what = "build.cc()", file = sources[missing[failed].i] }))
    end
    assert(fs.mkdir(cache, { parents = true }))
    for _, item in ipairs(missing) do
      assert(fs.rename(("%s/%d.o"):format(tmp, item.i), objects[item.i]))
    end
    for i, object in ipairs(objects) do made[object] = { cxx = cxx[i] } end
    return objects
  end

  -- The objects of a call, which must be ones this script built.
  local function built(call, input)
    local objects = specs.list(input)
    if not objects then
      wrong(t("{call}: objects is a list of what build.cc or build.archive returned",
        { call = call }))
    end
    local cxx = false
    for _, object in ipairs(objects) do
      if not made[object] then
        wrong(t("{call}: objects is a list of what build.cc or build.archive returned", { call = call }))
      end
      cxx = cxx or made[object].cxx
    end
    return cxx, objects
  end

  local function plain_name(call, name)
    if type(name) ~= "string" or not name:match("^[%w_][%w_.+-]*$") then
      wrong(t("{call}: the name is letters, digits, _ . + and -", { call = call }))
    end
  end

  ---A static archive of objects in build.out.
  ---@param name string
  ---@param objects string[]
  ---@return string path
  function api.archive(name, input)
    plain_name("build.archive", name)
    local cxx, objects = built("build.archive", input)
    local out = ("%s/work/lib%s.a"):format(request.out, name)
    fs.remove(out)
    local job = { "ar", "rcsD", out }
    for _, object in ipairs(objects) do job[#job + 1] = object end
    if run_all({ job }) then
      failure(t("archiving {what} failed (see the error above)", { what = name }))
    end
    made[out] = { cxx = cxx }
    return out
  end

  ---Declares the native module `name` the program may require.
  ---@param name string
  ---@param objects string[]
  function api.native(name, input)
    local ok, problem = require("luna.cmd.build.child").valid_module(name)
    if not ok then wrong(problem) end
    local cxx, objects = built("build.native", input)
    -- luaopen_<name> is the same for `a.b` and `a_b`, and a Lua library of
    -- the runtime has its name: both would be one module.
    local symbol = name:gsub("%.", "_")
    local clash = LUA_LIBRARIES[name] and name or (symbols[symbol] ~= name and symbols[symbol])
    if clash then
      error({
        code = "E1107",
        message = "",
        text = host.where() .. ": "
          .. t("the module name {name} clashes with {other} in build.lua", { name = name, other = clash }),
      }, 0)
    end
    symbols[symbol] = name
    if host.names[name] then
      error({
        code = "E1107",
        message = "",
        text = host.where() .. ": "
          .. t("the module name {name} is used twice in build.lua", { name = name }),
      }, 0)
    end
    host.names[name] = true
    local list = {}
    for i, object in ipairs(objects) do list[i] = object end
    host.natives[#host.natives + 1] = { name = name, objects = list, cxx = cxx }
  end

  ---Links an executable in build.out.
  ---@param spec table
  ---@return string path
  function api.executable(input)
    local spec = specs.take(input,
      { name = "scalar", objects = "list", libraries = "list", libdirs = "list", flags = "list", host = "scalar" })
    if not spec then wrong(t("build.executable needs a table, as { name = \"tool\", objects = objects }")) end
    plain_name("build.executable", spec.name)
    local cxx, objects = built("build.executable", spec.objects)
    local triple = triple_of(spec)
    -- (Clang's MinGW driver adds .exe to an output that has no extension)
    local out = ("%s/work/%s%s"):format(request.out, spec.name, triple:find("windows", 1, true) and ".exe" or "")
    fs.remove(out)
    local job = { cxx and "c++" or "cc" }
    for _, word in ipairs(object_flags(triple)) do job[#job + 1] = word end
    for _, word in ipairs(runtime.CFLAGS[request.mode]) do job[#job + 1] = word end
    for _, object in ipairs(objects) do job[#job + 1] = object end
    -- Directories of the project (or of luna's lib/luna) where `libraries` are
    -- searched, for prebuilt archives (`-L`). Each library found there is read
    -- by the linker, so it follows the rules of any read, links resolved.
    local libdirs = {}
    local child = require("luna.cmd.build.child")
    for _, dir in ipairs(strings("build.executable", spec, "libdirs")) do
      local ok, problem = child.valid_path(dir)
      if not ok then wrong(problem) end
      local absolute = request.root .. "/" .. dir
      local allowed, message = host.read_check(host.canonical(absolute), "build.executable()", absolute)
      if not allowed then refused("E1102", message) end
      libdirs[#libdirs + 1] = absolute
      job[#job + 1] = "-L" .. dir
    end
    for _, library in ipairs(strings("build.executable", spec, "libraries")) do
      if not library:match("^[%w_.+-]+$") then
        refused("E1103", t("{call}: a library is a name, as m or pthread (E1103)", { call = "build.executable" }))
      end
      -- A name with an extension is the file's, as the linker's -l:name.
      local whole = library:match("%.a$") or library:match("%.so$")
      for _, dir in ipairs(libdirs) do
        for _, candidate in ipairs({ dir .. "/" .. (whole and library or "lib" .. library .. ".a"),
          dir .. "/lib" .. library .. ".so" }) do
          local real = host.canonical(candidate)
          if fs.exists(candidate) then
            local allowed, message = host.read_check(real, "build.executable()", candidate)
            if not allowed then refused("E1102", message) end
          end
        end
      end
      job[#job + 1] = (whole and "-l:" or "-l") .. library
    end
    local flags = strings("build.executable", spec, "flags")
    check_flags("build.executable", flags, true)
    for _, flag in ipairs(flags) do job[#job + 1] = flag end
    local system = triple:find("%-apple%-darwin$") and "macos" or triple:find("windows") and "windows" or "linux"
    for _, flag in ipairs(runtime.ldflags({ os = system }, request.mode)) do job[#job + 1] = flag end
    job[#job + 1] = "-o"
    job[#job + 1] = out
    if run_all({ job }) then
      failure(t("linking {what} failed (see the error above)", { what = spec.name }))
    end
    made[out] = { cxx = cxx }
    return out
  end

  function api.cleanup()
    fs.remove(tmp, { recursive = true })
  end

  ---Whether this script built the file: what build.run and build.install accept.
  ---@param path string
  ---@return boolean
  function api.built(path)
    return made[path] ~= nil
  end

  return api
end

return compile
