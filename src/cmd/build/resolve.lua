-- From the entry file to the Lua modules that go into the binary: each
-- file is compiled (luna.internal.compile) and its literal requires are
-- followed recursively.
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local resolve = {}

-- Lua 5.1 libraries the VM already has.
local LUA_STDLIB = {
  _G = true,
  coroutine = true,
  debug = true,
  io = true,
  math = true,
  os = true,
  package = true,
  string = true,
  table = true,
}

-- @std modules that only exist inside luna. The ones that can go into a
-- binary: those written in Lua, embedded in luna (luna.internal.embedded),
-- and the native ones installed in lib/luna/std/<name>/ (internals/specs/std.md).
local STD_LUNA_ONLY = { cc = true }

-- The name a require of `name` points at in the program's graph (`edges`): @std.x and std.x are
-- "@std.x"; the Lua libraries the VM has are no node (nil).
function resolve.target(name)
  if LUA_STDLIB[name] then return nil end
  local std = name:match("^@std%.(.+)$") or name:match("^std%.(.+)$")
  return std and "@std." .. std or name
end

-- Is there a native @std module (or the core of a mixed one) installed in
-- lib/luna/std/<name>/?
function resolve.std_native(name)
  return fs.is_file(("%s/lib/luna/std/%s/native.c"):format(internal.prefix(), name))
end

local function directory(file)
  return file:match("^(.*)/[^/]*$") or "."
end

-- Search templates: the same ones `luna run` puts in package.path
-- (src/cmd/run/run.c), so a program finds the same modules, with the same
-- file names in tracebacks, in both modes.
function resolve.templates(entry)
  local dir = directory(entry)
  local templates = { dir .. "/?.lua", dir .. "/lib/?.lua" }
  -- The project's locked dependencies come after its own modules
  -- (internals/specs/dependencies.md): `.luna/deps/path`, the same templates `luna run` has.
  local absolute = fs.realpath(dir)
  local root = absolute and internal.find_root(absolute)
  if root then
    for _, template in ipairs(require("luna.cmd.deps.project").templates(root)) do templates[#templates + 1] = template end
  end
  return templates
end

-- entry: path of the entry .lua; generated: the modules build.lua made
-- ({name = file}, luna.cmd.build.script), found before the search path as
-- `luna run` finds them (chunkname @build/<name>.lua); natives: the native
-- modules it declared ({name = {name, objects, cxx}}), linked when required;
-- opts (luna test's program, luna.cmd.test.native): `templates` replaces the
-- search path, `modules` ({name = file}) are modules found there too, and
-- `root` is the root of the chunknames (else the entry's); `absent` ({name = true}, luna graph)
-- names modules that may be missing: they become `{name, absent = true}` with no code.
-- -> {entry = {path, chunkname, bytecode},
--     modules = {{name, path, chunkname, bytecode}, ...},  -- DFS, in require order;
--                                                          -- @std ones have no path
--     natives = {"json", "fs.native", "crypto.native.tls", ...},  -- native @std modules, cores of mixed
--                                            -- ones used, in require order
--     build_natives = {{name, objects, cxx}, ...},  -- build.lua's native modules the program requires
--     embeds = {{chunkname, file, dir, line, kind, patterns}, ...},  -- @std.embed declarations
--     edges = {{from, to, line}, ...},  -- every literal require, in require order (luna graph): `from` is a
--                                       -- module's name (the entry's is its chunkname), `to` the name of what
--                                       -- it found (@std ones canonical: "@std.fs", "@std.fs.native")
--     root = <absolute path>,  -- project root, or the entry's directory
--     warnings = {"file:line: ...", ...}}
-- Chunknames are relative to root, like in `luna run` (internals/specs/project.md);
-- diagnostics name files as they were given.
--    | nil, error, code (internals/specs/luna-lint.md: E01xx for a syntax error,
--      E03xx for modules, E0505 for an @std.embed declaration)
function resolve.program(entry, generated, natives, opts)
  generated = generated or {}
  natives = natives or {}
  opts = opts or {}
  local source = fs.read(entry)
  if not source then
    return nil, t("cannot read {path}", { path = entry }), "E0306"
  end

  local templates = opts.templates or resolve.templates(entry)
  local entry_path = assert(fs.realpath(entry))
  local entry_dir = entry_path:match("^(.*)/[^/]*$")
  entry_dir = entry_dir == "" and "/" or entry_dir
  local root = opts.root or internal.find_root(entry_dir) or entry_dir
  local program = { modules = {}, natives = {}, build_natives = {}, embeds = {}, edges = {}, warnings = {}, root = root }

  local function chunkname_of(file)
    local absolute = fs.realpath(file) or file
    if root == "/" then
      return "@" .. absolute:sub(2)
    end
    if absolute:sub(1, #root + 1) == root .. "/" then
      return "@" .. absolute:sub(#root + 2)
    end
    return "@" .. absolute
  end
  local seen = {}
  local add_module

  -- file: the path as given (diagnostics, directory); chunkname: the
  -- root-relative name ("@src/util.lua") or "@std/<name>.lua"; is_std: the
  -- file is the Lua of an @std module
  -- owner: the name the edges of its requires start from
  local function visit(file, chunkname, text, is_std, owner)
    local compiled, err = internal.compile(text, chunkname)
    if not compiled then
      local label = chunkname:sub(2)
      if err:sub(1, #label + 1) == label .. ":" then
        err = file .. err:sub(#label + 1)
      end
      local info = require("luna.cmd.diagnostics.classify").error(err, true)
      return nil, err, info and info.code or "E0199"
    end
    for _, e in ipairs(compiled.embed_errors) do
      return nil, ("%s:%d: %s"):format(file, e.line, e.message), "E0505"
    end
    for _, embed in ipairs(compiled.embeds) do
      program.embeds[#program.embeds + 1] = {
        chunkname = chunkname,
        file = file,
        dir = directory(file),
        line = embed.line,
        kind = embed.kind,
        patterns = embed.patterns,
      }
    end
    -- A dependency's own code is never reported (internals/specs/dependencies.md).
    for _, dynamic in ipairs(file:find("/.luna/deps/", 1, true) and {} or compiled.dynamic) do
      program.warnings[#program.warnings + 1] = ("%s:%d: "):format(file, dynamic.line)
        .. t("non-static require: the module must be included with a literal require or it will fail at runtime")
    end
    for _, required in ipairs(compiled.requires) do
      local to = resolve.target(required.name)
      if to then
        program.edges[#program.edges + 1] = { from = owner or chunkname, to = to, line = required.line }
      end
      local ok, add_err, code = add_module(required.name, file, required.line, is_std)
      if not ok then
        return nil, add_err, code
      end
    end
    return compiled
  end

  -- @std.<x>: std.<x> is an alias the runtime resolves to @std.<x>, so the
  -- module goes into the binary only once, under its canonical name.
  -- @std.<x>.native is the core of a mixed module, and @std.<x>.native.<part>
  -- a part of it with an entry of its own (linked only when required);
  -- @std.<x>.internal.<part> is a Lua file of a module that is not API:
  -- only @std code may require them (internals/specs/std-conventions.md).
  local function add_std(std, name, where, from_std)
    -- @std.build exists only in build.lua, which no program is resolved from.
    if std == "build" or std:match("^build%.") then
      return nil, where .. t("@std.build exists only in build.lua"), "E1111"
    end
    local owner = std:match("^([%w_]+)%.internal%.[%w_]+$")
    if owner and not from_std then
      return nil, where .. t("{name} is internal to @std.{owner}", { name = name, owner = owner }), "E0303"
    end
    local core = std:match("^([%w_]+)%.native$") or std:match("^([%w_]+)%.native%.[%w_]+$")
    if core then
      if not from_std then
        return nil, where .. t("{name} is internal to @std.{owner}", { name = name, owner = core }), "E0303"
      end
      if not resolve.std_native(core) then
        return nil, where .. t("unknown @std module: {name}", { name = name }), "E0302"
      end
      if not seen["@std." .. std] then
        seen["@std." .. std] = true
        program.natives[#program.natives + 1] = std
      end
      return true
    end
    if STD_LUNA_ONLY[std] then
      return nil, where .. t("{name} only exists inside luna (luna run); it cannot go into a binary", { name = name }),
        "E0304"
    end
    local canonical = "@std." .. std
    if seen[canonical] then
      return true
    end
    local source, chunkname = internal.embedded(canonical)
    if not source then
      if not std:match("^[%w_]+$") or not resolve.std_native(std) then
        return nil, where .. t("unknown @std module: {name}", { name = name }), "E0302"
      end
      seen[canonical] = true
      program.natives[#program.natives + 1] = std
      return true
    end
    seen[canonical] = true
    local module = { name = canonical, chunkname = chunkname }
    program.modules[#program.modules + 1] = module
    local compiled, err, code = visit(chunkname:sub(2), chunkname, source, true, canonical)
    if not compiled then
      return nil, err, code
    end
    module.bytecode = compiled.bytecode
    return true
  end

  function add_module(name, from, line, from_std)
    if LUA_STDLIB[name] or seen[name] then
      return true
    end
    local where = ("%s:%d: "):format(from, line)
    local std = name:match("^@std%.(.+)$") or name:match("^std%.(.+)$")
    if std then
      return add_std(std, name, where, from_std)
    end
    if name:match("^luna%.") then
      return nil, where .. t("{name} is an internal luna module", { name = name }), "E0304"
    end

    seen[name] = true
    if natives[name] then
      program.build_natives[#program.build_natives + 1] = natives[name]
      return true
    end
    if generated[name] then
      local file = generated[name]
      local text, read_err = fs.read(file)
      if not text then return nil, where .. read_err, "E0306" end
      local module = { name = name, path = file, chunkname = require("luna.cmd.build.inject").chunkname(name) }
      program.modules[#program.modules + 1] = module
      local compiled, err, code = visit(file, module.chunkname, text, nil, name)
      if not compiled then return nil, err, code end
      module.bytecode = compiled.bytecode
      return true
    end
    if opts.modules and opts.modules[name] then
      local file = opts.modules[name]
      local text, read_err = fs.read(file)
      if not text then return nil, where .. read_err, "E0306" end
      local module = { name = name, path = file, chunkname = chunkname_of(file) }
      program.modules[#program.modules + 1] = module
      local compiled, err, code = visit(file, module.chunkname, text, nil, name)
      if not compiled then return nil, err, code end
      module.bytecode = compiled.bytecode
      return true
    end
    local relative = name:gsub("%.", "/")
    local tried = {}
    for _, template in ipairs(templates) do
      local file = template:gsub("%?", (relative:gsub("%%", "%%%%")))
      local text = fs.read(file)
      if text then
        local module = { name = name, path = file, chunkname = chunkname_of(file) }
        program.modules[#program.modules + 1] = module
        local compiled, err, code = visit(file, module.chunkname, text, nil, name)
        if not compiled then
          return nil, err, code
        end
        module.bytecode = compiled.bytecode
        return true
      end
      tried[#tried + 1] = file
    end
    if opts.absent and opts.absent[name] then
      -- luna graph: a module of a locked package whose tree is not on disk is a node, never fetched
      program.modules[#program.modules + 1] = { name = name, absent = true }
      return true
    end
    return nil, where .. t("module not found: {name}", { name = name }) .. "\n  " .. t("searched in:") .. "\n    "
      .. table.concat(tried, "\n    "), "E0301"
  end

  local chunkname = chunkname_of(entry)
  local compiled, err, code = visit(entry, chunkname, source)
  if not compiled then
    return nil, err, code
  end
  program.entry = { path = entry, chunkname = chunkname, bytecode = compiled.bytecode }
  return program
end

return resolve
