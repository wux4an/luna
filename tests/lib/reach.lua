-- The reach maps of the tests (internals/specs/test-selection.md): what a luna process recorded
-- under LUNA_REACH (src/runtime/runtime.c) turned into repository paths, and the files that keep
-- them in build/tests/reach/, one per item, with what they were recorded from.
local crypto = require("@std.crypto")
local fs = require("@std.fs")

local reach = {}

---The format of the files below; a file of another one counts as no map.
reach.VERSION = 2

local function starts(text, prefix)
  return text:sub(1, #prefix) == prefix
end

---The source file of an embedded Lua module of luna's command line (the way scripts/lib/embed_lua.lua
---names them), or nil. @std's modules are kept by module, as a directory (see `resolve`).
---@param name string `luna.cmd.fmt.format`
---@param exists fun(path: string): boolean
---@return string?
function reach.module_path(name, exists)
  local candidates = {}
  local function join(base, parts, from)
    local list = {}
    for i = from, #parts do list[#list + 1] = parts[i] end
    return base .. table.concat(list, "/")
  end
  local parts = {}
  for part in name:gmatch("[^.]+") do parts[#parts + 1] = part end
  if parts[1] == "luna" and parts[2] == "cmd" then
    if #parts == 2 then
      candidates = { "src/cmd/cmd.lua" }
    else
      candidates = { join("src/cmd/", parts, 3) .. ".lua", join("src/cmd/", parts, 3) .. "/" .. parts[#parts] .. ".lua" }
    end
  elseif parts[1] == "luna" and parts[2] == "i18n" and #parts == 3 then
    candidates = { "src/i18n/" .. parts[3] .. ".lua" }
  end
  for _, candidate in ipairs(candidates) do
    if exists(candidate) then return candidate end
  end
  return nil
end

-- Paths under these are never what a test reaches: outputs, mirrors, the project's own state.
local IGNORED = { "build/", "lib/", ".luna/", ".git/" }

---The lines a luna process recorded as repository paths: a file inside `root`, the source of an
---embedded module of the command line, and for @std a module's whole directory (`src/std/<m>/`):
---requiring any part of a module, or opening its native core, reaches all of it. A module of luna's
---command line reaches the luna modules it requires (the `e<module> <required>` lines: the command
---line loads every command to start, and the edges say which of that the command that ran needs).
---@param lines string[] `f<absolute path>`, `m<module>`, `n<module>`, `e<module> <required>`
---@param root string the repository, as luna sees paths (its real path)
---@param exists fun(path: string): boolean
---@param real? fun(path: string): string? the real path of a file (default: `fs.realpath`), for a file recorded through a link
---@return string[] paths sorted, without repetitions
function reach.resolve(lines, root, exists, real)
  real = real or fs.realpath
  local set = {}
  local resolved = {}
  local edges, names, queue = {}, {}, {}
  for _, line in ipairs(lines) do
    local parent, child = line:match("^e(%S+) (%S+)$")
    -- (the app, luna.cmd, requires every command to build its command line: `luna version` or a tool
    -- does not use them, only the libraries the app itself uses)
    if parent and parent == "luna.cmd" and not starts(child, "luna.cmd.lib.") then
      -- not an edge
    elseif parent then
      edges[parent] = edges[parent] or {}
      edges[parent][#edges[parent] + 1] = child
    elseif line:sub(1, 1) == "m" and not names[line:sub(2)] then
      names[line:sub(2)] = true
      queue[#queue + 1] = line:sub(2)
    end
  end
  local at = 1
  while at <= #queue do
    for _, child in ipairs(edges[queue[at]] or {}) do
      -- (only luna's own modules: what a command requires of @std at load is not what a test uses of it)
      if not names[child] and starts(child, "luna.") then
        names[child] = true
        queue[#queue + 1] = child
      end
    end
    at = at + 1
  end
  local all = {}
  for _, line in ipairs(lines) do
    if line:sub(1, 1) ~= "m" and line:sub(1, 1) ~= "e" then all[#all + 1] = line end
  end
  for _, name in ipairs(queue) do all[#all + 1] = "m" .. name end
  for _, line in ipairs(all) do
    local kind, rest = line:sub(1, 1), line:sub(2)
    if kind == "f" then
      if rest:sub(1, 1) == "/" and not starts(rest, root .. "/") then
        -- a checkout reached through a link (or a path with `..`): the real path decides
        if resolved[rest] == nil then resolved[rest] = real(rest) or false end
        rest = resolved[rest] or rest
      end
      if starts(rest, root .. "/") then
        local relative = rest:sub(#root + 2)
        local ignored = false
        for _, prefix in ipairs(IGNORED) do ignored = ignored or starts(relative, prefix) end
        if not ignored then set[relative] = true end
      end
    elseif kind == "m" and starts(rest, "@std.") then
      local module = rest:match("^@std%.([^.]+)")
      if module then set["src/std/" .. module .. "/"] = true end
    elseif kind == "m" then
      local path = reach.module_path(rest, exists)
      if path then set[path] = true end
    elseif kind == "n" then
      local module = rest:match("^@std%.([^.]+)")
      if module then set["src/std/" .. module .. "/"] = true end
    end
  end
  local paths = {}
  for path in pairs(set) do paths[#paths + 1] = path end
  table.sort(paths)
  return paths
end

local function read_lines(path, into)
  for line in (fs.read(path) or ""):gmatch("[^\n]+") do into[#into + 1] = line end
end

local function read_tree(dir, into)
  for entry in fs.walk(dir) do
    if entry.type == "file" and entry.path:match("/reach$") then read_lines(entry.path, into) end
  end
end

---What the process that starts a suite (`luna test`, a shell script's `luna`) recorded: it says which
---test items its own code reaches (the runner: luna.cmd.test.*, luna.cmd.lib.*, the runtime), never what
---@std it loaded to start, which is no test's use of it (a change of @std.csv is csv's tests').
---@param lines string[]
---@return string[]
function reach.runner_lines(lines)
  local out = {}
  for _, line in ipairs(lines) do
    local kind, rest = line:sub(1, 1), line:sub(2)
    local std = (kind == "m" or kind == "n") and starts(rest, "@std.")
    local std_file = kind == "f" and rest:find("/src/std/", 1, true)
    if not std and not std_file and kind ~= "n" then out[#out + 1] = line end
  end
  return out
end

---What the processes of one item recorded, from the directory LUNA_REACH named for its run.
---The item's own directory (`luna test` makes one per file, named by `key`) and what the run's
---own processes recorded at the top (the test driver, as `runner_lines` keeps them); an item without a
---directory of its own (a script) has everything the run recorded, the top the same way.
---@param dir string
---@param key string
---@return string[] lines
function reach.collect(dir, key)
  local lines = {}
  if fs.is_dir(dir .. "/" .. key) then
    local top = {}
    read_lines(dir .. "/reach", top)
    for _, line in ipairs(reach.runner_lines(top)) do lines[#lines + 1] = line end
    read_tree(dir .. "/" .. key, lines)
  else
    read_tree(dir, lines)
  end
  return lines
end

---The sha256 of an item's file, which says whether a map still describes it.
---@param path string
---@return string?
function reach.sha(path)
  local text = fs.read(path)
  return text and crypto.sha256(text)
end

local function file_of(store, key)
  return store .. "/" .. key .. ".txt"
end

---Keeps the map of an item.
---@param store string build/tests/reach
---@param key string
---@param map {sha: string, luna: string, paths: string[], partial?: boolean} `partial`: the run skipped tests
function reach.save(store, key, map)
  local out = { "luna-reach " .. reach.VERSION, "item " .. map.sha, "luna " .. map.luna }
  if map.partial then out[#out + 1] = "#partial" end
  for _, path in ipairs(map.paths) do out[#out + 1] = path end
  assert(fs.write(file_of(store, key), table.concat(out, "\n") .. "\n", { parents = true, atomic = true }))
end

---The map kept for an item, or nil (none, unreadable or of another format).
---@param store string
---@param key string
---@return {sha: string, luna: string, paths: string[], partial: boolean}?
function reach.load(store, key)
  local text = fs.read(file_of(store, key))
  if not text then return nil end
  local version, sha, luna, body = text:match("^luna%-reach (%d+)\nitem (%x+)\nluna ([^\n]*)\n(.*)$")
  if tonumber(version) ~= reach.VERSION then return nil end
  local paths, partial = {}, false
  for path in body:gmatch("[^\n]+") do
    if path == "#partial" then
      partial = true
    else
      paths[#paths + 1] = path
    end
  end
  return { sha = sha, luna = luna, paths = paths, partial = partial }
end

---Forgets the map of an item (a failed run proves nothing about what it reached).
---@param store string
---@param key string
function reach.drop(store, key)
  fs.remove(file_of(store, key))
end

return reach
