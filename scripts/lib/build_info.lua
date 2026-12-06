-- What a luna build knows about itself (internals/specs/build-info.md): the version
-- from Luna.toml, the commit read from `.git` as plain files (luna runs no git), and
-- the header `build/gen/luna_build.h` those make. Pure: it reads through an `fs` table
-- (`read(path) -> string?`), so build.lua (@std.fs), xmake's script (io.readfile) and
-- the unit tests (fixture directories) share it. Plain Lua 5.1 code that runs under
-- xmake's Lua too, with no requires. Nothing here may depend on the clock.

local build_info = {}

---Channel of a build of a commit that is not a release: the waxing moon.
build_info.CHANNEL = "creciente"

---How many characters of the sha a version shows.
build_info.SHORT = 7

local function trim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end

local function is_sha(text) return text ~= nil and text:match("^%x+$") ~= nil and #text >= 40 end

---The `[package] version` of a Luna.toml text.
---@param text string
---@return string? version
function build_info.package_version(text)
  local inside = false
  for line in (text .. "\n"):gmatch("(.-)\r?\n") do
    local header = line:match("^%s*%[([^%]]*)%]%s*")
    if header then
      inside = trim(header) == "package"
    elseif inside then
      local value = line:match('^%s*version%s*=%s*"([^"]*)"')
      if value then return value end
    end
  end
  return nil
end

---The LLVM version of scripts/alpine.lock's `llvm-tag` line.
---@param text string
---@return string? version
function build_info.llvm_version(text)
  for line in (text .. "\n"):gmatch("(.-)\r?\n") do
    local tag = line:match("^llvm%-tag%s+llvmorg%-(%S+)")
    if tag then return tag end
  end
  return nil
end

---The Lua release of lua.h.
---@param text string
---@return string? version
function build_info.lua_version(text) return text:match('#define%s+LUA_RELEASE%s+"Lua%s+([^"]+)"') end

-- The directory with refs and packed-refs, and the one with HEAD: a plain `.git`, or what
-- a `.git` file (a worktree, a submodule) points at, with its `commondir`.
local function git_dirs(dir, fs)
  local head_dir = dir .. "/.git"
  if fs.read(head_dir .. "/HEAD") == nil then
    local pointer = fs.read(head_dir)
    local target = pointer and pointer:match("^gitdir:%s*(.-)%s*$")
    if not target then return nil end
    if target:sub(1, 1) ~= "/" then target = dir .. "/" .. target end
    head_dir = target
    if fs.read(head_dir .. "/HEAD") == nil then return nil end
  end
  local common = fs.read(head_dir .. "/commondir")
  common = common and trim(common)
  local refs_dir = head_dir
  if common and common ~= "" then refs_dir = common:sub(1, 1) == "/" and common or (head_dir .. "/" .. common) end
  return head_dir, refs_dir
end

-- The sha a ref names: its loose file, else packed-refs. Also gives the peeled sha of a
-- packed annotated tag (the line `^<sha>` after it).
local function resolve(refs_dir, name, fs)
  local loose = fs.read(refs_dir .. "/" .. name)
  if loose then
    local value = trim(loose)
    if is_sha(value) then return value end
    local symbolic = value:match("^ref:%s*(%S+)")
    if symbolic and symbolic ~= name then return resolve(refs_dir, symbolic, fs) end
    return nil
  end
  local packed = fs.read(refs_dir .. "/packed-refs")
  if not packed then return nil end
  local found, peeled
  for line in (packed .. "\n"):gmatch("(.-)\r?\n") do
    local sha, ref = line:match("^(%x+)%s+(%S+)$")
    if found and not ref then
      peeled = line:match("^%^(%x+)$")
      break
    end
    if found then break end
    if sha and ref == name then found = sha end
  end
  if found then return found, peeled end
  return nil
end

---The commit HEAD points at and whether the tag `v<base>` names it.
---@param dir string the project's root
---@param fs {read: fun(path: string): string?}
---@param base string Luna.toml's version
---@return string commit the full sha, "" when there is no repository
---@return boolean release
function build_info.git(dir, fs, base)
  local head_dir, refs_dir = git_dirs(dir, fs)
  if not head_dir then return "", false end
  local head = fs.read(head_dir .. "/HEAD")
  local value = trim(head)
  local commit
  if is_sha(value) then
    commit = value
  else
    local ref = value:match("^ref:%s*(%S+)")
    commit = ref and resolve(refs_dir, ref, fs)
  end
  if not commit then return "", false end
  local tag, peeled = resolve(refs_dir, "refs/tags/v" .. base, fs)
  -- An annotated tag's own sha is the tag object's: the peeled line has the commit's.
  return commit, tag ~= nil and (tag == commit or peeled == commit)
end

---The version and the other fields a build knows.
---@param opts {base: string, commit: string, release: boolean, lua: string, llvm: string, target: string}
---@return table fields
function build_info.fields(opts)
  local commit = opts.commit or ""
  local channel = (opts.release or commit == "") and "" or build_info.CHANNEL
  local version = opts.base
  if channel ~= "" then version = ("%s-%s+%s"):format(opts.base, channel, commit:sub(1, build_info.SHORT)) end
  return {
    version = version,
    base = opts.base,
    channel = channel,
    commit = commit,
    lua = opts.lua,
    llvm = opts.llvm,
    target = opts.target,
  }
end

---The fields of the repository at `root`.
---@param root string
---@param fs {read: fun(path: string): string?}
---@param target string the host triple
---@return table? fields
---@return string? message
function build_info.collect(root, fs, target)
  local toml = fs.read(root .. "/Luna.toml")
  local base = toml and build_info.package_version(toml)
  if not base then return nil, "Luna.toml has no [package] version" end
  local lock = fs.read(root .. "/scripts/alpine.lock")
  local llvm = lock and build_info.llvm_version(lock)
  if not llvm then return nil, "scripts/alpine.lock has no llvm-tag" end
  local header = fs.read(root .. "/deps/lua-5.1.5/src/lua.h")
  local lua = header and build_info.lua_version(header)
  if not lua then return nil, "deps/lua-5.1.5/src/lua.h is missing: fetch the sources first" end
  local commit, release = build_info.git(root, fs, base)
  return build_info.fields({ base = base, commit = commit, release = release, lua = lua, llvm = llvm, target = target })
end

local function quote(text) return '"' .. text:gsub("[\\\"]", "\\%0") .. '"' end

---The text of build/gen/luna_build.h.
---@param fields table from `fields`
---@return string c
function build_info.header(fields)
  local rows = {
    { "LUNA_VERSION", fields.version },
    { "LUNA_VERSION_BASE", fields.base },
    { "LUNA_CHANNEL", fields.channel },
    { "LUNA_COMMIT", fields.commit },
    { "LUNA_LUA_VERSION", fields.lua },
    { "LUNA_LLVM_VERSION", fields.llvm },
    { "LUNA_TARGET", fields.target },
  }
  local lines = {
    "/* Generated by scripts/lib/build_info.lua: do not edit. */",
    "#ifndef LUNA_BUILD_H",
    "#define LUNA_BUILD_H",
    "",
  }
  for _, row in ipairs(rows) do lines[#lines + 1] = ("#define %-18s %s"):format(row[1], quote(row[2])) end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "#endif"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

-- xmake's `import` takes a module's globals, not its returned table: under xmake's Lua 5.4
-- the module's environment is `_ENV` (nil in luna's Lua 5.1, where `require` takes the table).
---@diagnostic disable-next-line: undefined-global
local env = _ENV
if env then
  for name, value in pairs(build_info) do env[name] = value end
end

return build_info
