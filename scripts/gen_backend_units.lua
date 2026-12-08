-- Writes scripts/lib/backend_src_units.lua: what luna compiles of LLVM and Clang when the backend is made from
-- sources (internals/specs/release-pipeline.md, phase 5b), read from the CMake files of the pinned LLVM tree.
--
--   luna run scripts/gen_backend_units.lua <llvm-project dir> <closure file>
--
-- <closure file> is what `luna ld.lld -r --why-extract=<file>` writes for the backend of Linux (the members of Alpine's
-- static libraries that `libluna_backend.a` pulls in): the generated file lists the sources of those members only, and
-- the tablegen commands of the targets luna builds. Run it again, and review the diff, when LLVM's version changes.
local fs = require("@std.fs")

local root, closure_file = arg[1], arg[2]
assert(root and closure_file, "usage: gen_backend_units.lua <llvm-project> <why-extract file>")

-- Targets luna builds code generators for (cc1 initializes the ones in Targets.def).
local TARGETS = { X86 = true, AArch64 = true, RISCV = true }
local OTHER_TARGETS = {
  "AMDGPU", "ARM", "AVR", "BPF", "Hexagon", "Lanai", "LoongArch", "MSP430", "Mips", "NVPTX", "PowerPC", "SPIRV", "Sparc",
  "SystemZ", "VE", "WebAssembly", "XCore",
}
-- Libraries of the closure that came in by accident (an inline symbol of libstdc++ found first in clangd's objects).
local SKIP_LIBS = { clangDaemon = true, clangdSupport = true }

local function skip_lib(name)
  if SKIP_LIBS[name] then return true end
  for _, target in ipairs(OTHER_TARGETS) do
    if name:match("^LLVM" .. target .. "[A-Z]") or name == "LLVM" .. target then return true end
  end
  return false
end

local function read(path) return assert(fs.read(root .. "/" .. path), path) end

---CMake text without comments.
local function clean(text) return (text:gsub("#[^\n]*", "")) end

---Every command call of a CMake text: {name, args (a string)}.
local function commands(text)
  local list = {}
  local at = 1
  while true do
    local s, e, name = text:find("([%w_]+)%s*%(", at)
    if not s then break end
    local depth, i = 1, e + 1
    while depth > 0 and i <= #text do
      local c = text:sub(i, i)
      if c == "(" then depth = depth + 1 elseif c == ")" then depth = depth - 1 end
      i = i + 1
    end
    list[#list + 1] = { name = name:lower(), args = text:sub(e + 1, i - 2) }
    at = i
  end
  return list
end

local function words(args)
  local list = {}
  for word in args:gmatch("%S+") do list[#list + 1] = word end
  return list
end

local SOURCE = "%.[cC][pP]*[pP]*$"
local function is_source(word)
  return word:match("%.cpp$") or word:match("%.c$") or word:match("%.cc$") or
    word:match("%.S$")
end
local STOP = {
  LINK_COMPONENTS = true,
  DEPENDS = true,
  ADDITIONAL_HEADER_DIRS = true,
  LINK_LIBS = true,
  ENABLE_PLUGINS = true,
  SHARED = true,
  STATIC = true,
  BUILDTREE_ONLY = true,
  PARTIAL_SOURCES_INTENDED = true,
  NO_INSTALL_RPATH = true,
  ADD_TO_COMPONENT = true,
  COMPONENT_LIB = true,
  MODULE = true,
  OBJECT = true,
  LLVM_COMPONENT_DEPENDS = true,
  NO_EXPORT = true,
  DISABLE_LLVM_LINK_LLVM_DYLIB = true,
  OBJLIB = true,
  INSTALL_WITH_TOOLCHAIN = true,
}

local libs_by_name = {}

---Finds the libraries a CMake file defines.
local function scan_libs(dir)
  local text = clean(read(dir .. "/CMakeLists.txt"))
  for _, cmd in ipairs(commands(text)) do
    local name
    local w = words(cmd.args)
    if cmd.name == "add_llvm_target" then
      name = "LLVM" .. w[1]
    elseif cmd.name == "add_llvm_component_library" or cmd.name == "add_llvm_library" then
      name = w[1]
    elseif cmd.name == "add_clang_library" then
      name = w[1]
    end
    if name then
      local files = {}
      for i = 2, #w do
        if STOP[w[i]] then break end
        if is_source(w[i]) then files[#files + 1] = w[i] end
      end
      if libs_by_name[name] and #files > 0 then
        -- (a name defined twice: LLVM has a few alternatives under conditions)
      end
      libs_by_name[name] = { dir = dir, files = files, text = cmd.args }
    end
  end
end

local function walk(dir, fn)
  for _, entry in ipairs(assert(fs.list(root .. "/" .. dir))) do
    local name = entry.name or entry
    if fs.is_dir(root .. "/" .. dir .. "/" .. name) then
      walk(dir .. "/" .. name, fn)
    elseif name == "CMakeLists.txt" then
      fn(dir)
    end
  end
end

walk("llvm/lib", scan_libs)
walk("clang/lib", scan_libs)

-- The closure: lib -> member files.
local members = {}
local order = {}
for line in assert(fs.lines(closure_file)) do
  local extracted = line:match("^[^\t]*\t([^\t]*)")
  local lib, member = (extracted or ""):match("/lib([^/]+)%.a%(([^)]+)%)")
  if lib then
    if not members[lib] then
      members[lib] = {}
      order[#order + 1] = lib
    end
    members[lib][#members[lib] + 1] = member:gsub("%.o$", "")
  end
end
table.sort(order)

local libs = {}
local missing = {}
for _, name in ipairs(order) do
  if not skip_lib(name) then
    local info = libs_by_name[name]
    if not info then
      missing[#missing + 1] = name .. " (no CMake definition)"
    else
      local want = {}
      for _, member in ipairs(members[name]) do want[member] = true end
      local files = {}
      local found = {}
      for _, file in ipairs(info.files) do
        local base = file:match("[^/]+$")
        if want[base] then
          files[#files + 1] = file
          found[base] = true
        end
      end
      for member in pairs(want) do
        if not found[member] then
          -- (a list that CMake builds with variables or conditions: look for the file under the library's directory)
          local hits = assert(fs.glob(root .. "/" .. info.dir .. "/**/" .. member))
          if #hits == 1 and not member:match("%.S$") then
            files[#files + 1] = hits[1]:sub(#root + #info.dir + 3)
            found[member] = true
          elseif member:match("%.S$") then
            found[member] = true -- (assembly is not used: the C versions are)
          else
            missing[#missing + 1] = name .. ": " .. member .. " (" .. #hits .. " files)"
          end
        end
      end
      table.sort(files)
      libs[#libs + 1] = { name = name, dir = info.dir, files = files }
    end
  end
end

-- tablegen: the commands of the CMake files that matter, with the .td they read.
local gens = {}

local function dirname(path) return path:match("^(.*)/[^/]*$") end

---Resolves the CMake variables the tablegen lines use.
local function subst(text, dir)
  text = text:gsub("%${CMAKE_CURRENT_SOURCE_DIR}", dir)
  text = text:gsub("%${PROJECT_SOURCE_DIR}", "llvm")
  text = text:gsub("%${LLVM_MAIN_SRC_DIR}", "llvm")
  text = text:gsub("%${CLANG_SOURCE_DIR}", "clang")
  return text
end

local function norm(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." then parts[#parts] = nil elseif part ~= "." then parts[#parts + 1] = part end
  end
  return table.concat(parts, "/")
end

local function quoted_words(args)
  -- (arguments with quotes: -combiners="X" keeps its quotes out)
  local list = {}
  for word in args:gmatch("%S+") do list[#list + 1] = (word:gsub('"', "")) end
  return list
end

local function scan_tablegen(dir, only)
  local text = clean(read(dir .. "/CMakeLists.txt"))
  local source
  local function add(tool, out, source_td, args, extra_includes)
    local resolved = (source_td:match("^llvm/") or source_td:match("^clang/")) and norm(source_td)
      or norm(dir .. "/" .. source_td)
    local includes = {}
    for _, inc in ipairs(extra_includes or {}) do
      includes[#includes + 1] = (inc:match("^llvm/") or inc:match("^clang/")) and norm(inc) or norm(dir .. "/" .. inc)
    end
    gens[#gens + 1] = { tool = tool, dir = dir, out = out, source = resolved, args = args, includes = includes }
  end
  local function expand(cmd_name, w)
    local result = {}
    if cmd_name == "clang_diag_gen" then
      local c = w[1]
      local function one(out, flags)
        result[#result + 1] = { "clang", out, "Diagnostic.td", flags }
      end
      one("Diagnostic" .. c .. "Kinds.inc", { "-gen-clang-diags-defs", "-clang-component=" .. c })
      one("Diagnostic" .. c .. "Enums.inc", { "-gen-clang-diags-enums", "-clang-component=" .. c })
      one("Diagnostic" .. c .. "CompatIDs.inc", { "-gen-clang-diags-compat-ids", "-clang-component=" .. c })
      one("Diagnostic" .. c .. "Interface.inc", { "-gen-clang-diags-iface", "-clang-component=" .. c })
    end
    return result
  end
  for _, cmd in ipairs(commands(text)) do
    local w = quoted_words(subst(cmd.args, dir))
    if cmd.name == "set" and w[1] == "LLVM_TARGET_DEFINITIONS" then
      source = w[2]
    elseif cmd.name == "tablegen" and w[1] == "LLVM" then
      local args, includes = {}, {}
      local i = 3
      while i <= #w do
        if w[i] == "EXTRA_INCLUDES" then
          includes[#includes + 1] = w[i + 1]
          i = i + 2
        elseif w[i]:match("^%-I.") then
          includes[#includes + 1] = w[i]:sub(3)
          i = i + 1
        else
          args[#args + 1] = w[i]
          i = i + 1
        end
      end
      add("llvm", w[2], source, args, includes)
    elseif cmd.name == "clang_tablegen" then
      local args, src, includes = {}, nil, {}
      local i = 2
      while i <= #w do
        if w[i] == "SOURCE" then
          src = w[i + 1]
          i = i + 2
        elseif w[i] == "TARGET" or w[i] == "DEPENDS" then
          i = i + 2
        elseif w[i] == "-I" then
          includes[#includes + 1] = w[i + 1]
          i = i + 2
        else
          args[#args + 1] = w[i]
          i = i + 1
        end
      end
      add("clang", w[1], src, args, includes)
    elseif cmd.name == "clang_diag_gen" then
      for _, e in ipairs(expand(cmd.name, w)) do add(e[1], e[2], e[3], e[4], {}) end
    end
  end
end

for _, dir in ipairs({
  "llvm/include/llvm/IR", "llvm/include/llvm/CodeGen", "llvm/include/llvm/TargetParser", "llvm/include/llvm/Analysis",
  "llvm/include/llvm/Frontend/OpenMP", "llvm/include/llvm/Frontend/OpenACC", "llvm/lib/Target/X86",
  "llvm/lib/Target/AArch64", "llvm/lib/Target/RISCV", "clang/include/clang/AST", "clang/include/clang/Basic",
  "clang/include/clang/Options", "clang/include/clang/Parse", "clang/include/clang/Sema",
  "clang/include/clang/Serialization", "clang/include/clang/StaticAnalyzer/Checkers", "clang/lib/AST", "clang/lib/Sema",
  "llvm/lib/ToolDrivers/llvm-dlltool", "llvm/lib/ToolDrivers/llvm-lib",
}) do
  scan_tablegen(dir)
end

-- the tools' own sources
local function tool_sources(dir, name)
  local text = clean(read(dir .. "/CMakeLists.txt"))
  for _, cmd in ipairs(commands(text)) do
    if cmd.name == "add_tablegen" and words(cmd.args)[1] == name then
      local list = {}
      for _, word in ipairs(words(cmd.args)) do
        if word:match("%.cpp$") then list[#list + 1] = word end
      end
      return list
    end
  end
  error("no " .. name .. " in " .. dir)
end

local out = {}
local function emit(s) out[#out + 1] = s end

emit("-- Generated by scripts/gen_backend_units.lua from the pinned LLVM's CMake files (do not edit by hand).")
emit("-- What the backend compiles of LLVM and Clang for a target Alpine has no packages for, and what llvm-tblgen")
emit("-- and clang-tblgen write for it (internals/specs/release-pipeline.md, phase 5b).")
emit("return {")
emit("  llvm_tblgen = {")
for _, f in ipairs(tool_sources("llvm/utils/TableGen", "llvm-tblgen")) do emit(('    "%s",'):format(f)) end
emit("  },")
emit("  clang_tblgen = {")
for _, f in ipairs(tool_sources("clang/utils/TableGen", "clang-tblgen")) do emit(('    "%s",'):format(f)) end
emit("  },")
emit("  libs = {")
for _, lib in ipairs(libs) do
  emit(("    { name = %q, dir = %q, files = {"):format(lib.name, lib.dir))
  local line = "     "
  for _, f in ipairs(lib.files) do
    if #line + #f + 4 > 118 then
      emit(line)
      line = "     "
    end
    line = line .. (' "%s",'):format(f)
  end
  if #line > 5 then emit(line) end
  emit("    } },")
end
emit("  },")
emit("  tablegen = {")
for _, g in ipairs(gens) do
  local args = {}
  for _, a in ipairs(g.args) do args[#args + 1] = ("%q"):format(a) end
  local inc = {}
  for _, a in ipairs(g.includes or {}) do inc[#inc + 1] = ("%q"):format(a) end
  emit(("    { tool = %q, dir = %q, out = %q, source = %q, args = { %s }, includes = { %s } },"):format(g.tool, g.dir,
    g.out, g.source, table.concat(args, ", "), table.concat(inc, ", ")))
end
emit("  },")
emit("}")
assert(fs.write("scripts/lib/backend_src_units.lua", table.concat(out, "\n") .. "\n"))

local total = 0
for _, lib in ipairs(libs) do total = total + #lib.files end
io.stderr:write(("%d libraries, %d sources, %d tablegen commands\n"):format(#libs, total, #gens))
for _, m in ipairs(missing) do io.stderr:write("missing: " .. m .. "\n") end
