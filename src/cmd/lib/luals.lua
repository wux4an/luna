-- LuaLS, luna's companion (internals/specs/luals.md): found next to luna in
-- lib/luna/tools/luals/ (never on the host's PATH) and run with luna's
-- settings: Lua 5.1, @std as a library, luna's plugin. Its logs and
-- generated meta live in luna's cache, never in the project or the install.
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local luals = {}

---LuaLS's executable in `home`: `bin/lua-language-server`, with `.exe` on Windows (LuaLS finds its files from the name it
---was started with, so it is given whole).
---@param home string
---@return string
local function binary(home)
  local plain = home .. "/bin/lua-language-server"
  if not fs.is_file(plain) and fs.is_file(plain .. ".exe") then return plain .. ".exe" end
  return plain
end

---The install's directory, or nil and a message when it is missing.
---@param prefix? string luna's install prefix (default: this luna's)
---@return string? home
---@return string? message
function luals.home(prefix)
  local home = (prefix or internal.prefix()) .. "/lib/luna/tools/luals"
  -- (Windows: `lua-language-server.exe`; spawning a program finds it without the extension)
  if not fs.is_file(home .. "/bin/lua-language-server") and not fs.is_file(home .. "/bin/lua-language-server.exe") then
    return nil, t("LuaLS is not installed in {path} (build luna with xmake)", { path = home })
  end
  return home
end

-- LuaLS's version, from the changelog it shows with --version.
local function version_of(home)
  local text = fs.read(home .. "/changelog.md") or ""
  return text:match("## (%d+%.%d+%.%d+)") or "unknown"
end

-- A fresh directory for one run under luna's cache (unique, never another
-- run's), and the meta directory of this LuaLS version (LuaLS writes its
-- standard library's definitions there once). Without a cache (no HOME),
-- `temporary` lets a temporary directory hold both, gone with the run
-- (luna doc's model, which luna test needs for the doctests).
local function workspace(home, temporary)
  local cache, cache_err = require("luna.cmd.build.runtime").cache_dir()
  if not cache and not temporary then return nil, cache_err end
  if not cache then
    local run, err = fs.temp_dir({ prefix = "luna-luals-" })
    if not run then return nil, err end
    return run, run .. "/meta"
  end
  local base = cache .. "/luals"
  local meta = base .. "/meta-" .. version_of(home)
  local ok, mkdir_err = fs.mkdir(meta, { parents = true })
  if not ok then return nil, mkdir_err end
  local run, run_err = fs.temp_dir({ dir = base, prefix = "run-" })
  if not run then return nil, run_err end
  return run, meta
end

-- LuaLS's threads talk through channels that bee.lua makes on Windows with a socket pair, and the pair is found
-- through a file in the temporary directory with a name that is always the same (`bee1.tmp`): two LuaLS that start
-- at the same moment read each other's port, so one fails with "Duplicate channel 'task:N'" or waits for ever. Each
-- LuaLS gets a temporary directory of its own (its `run` directory); elsewhere nothing changes.
---@param run string
---@return table<string, string>?
local function own_temp(run)
  if package.config:sub(1, 1) ~= "\\" then return nil end
  local dir = run:gsub("/", "\\")
  return { TEMP = dir, TMP = dir }
end

---luna's settings for LuaLS: Lua 5.1, @std as a library, luna's plugin,
---and modules found only as `luna run` finds them (`paths`, relative to
---the checked directory: `?.lua` and `lib/?.lua` by default). `globals`:
---names a host defines; `ignore`: directories left out (gitignore
---patterns); `statuses`: a diagnostic's name -> "Any!" (checked) or
---"None!" (not); `std_source`: luna's own src/std, when it is what is
---checked, and `std_library` that only a part of it is (a module, a file):
---the rest of its sources are LuaLS's library, so the types the part uses
---from other modules are known and none of them is checked; `templates`:
---`.lt` files are Lua (luna lsp), their chunk given by luna's plugin.
---@param home string
---`generated`: the directory of the modules build.lua generated
---(`<root>/.luna/build/modules`), a library of its own where `?.lua` finds them.
---`build_script`: the project's build script, relative to the workspace.
---@param opts? {build_script?: string, generated?: string, libraries?: string[], paths?: string[], globals?: string[], ignore?: string[], statuses?: table<string, string>, std_source?: string, std_library?: boolean, templates?: boolean, library?: boolean}
---@return table
function luals.settings(home, opts)
  opts = opts or {}
  local settings = {
    ["runtime.version"] = "Lua 5.1",
    ["runtime.path"] = opts.paths or { "?.lua", "lib/?.lua" },
    ["runtime.pathStrict"] = true,
    ["workspace.library"] = { home .. "/luna/library" },
    ["runtime.plugin"] = home .. "/luna/plugin.lua",
    -- Directories left out are luna's (`ignore`): a .gitignore would
    -- change a check without changing its cache key.
    ["workspace.useGitIgnore"] = false,
    -- `_` and `_name` mark a value kept on purpose (L3001's advice).
    ["diagnostics.unusedLocalExclude"] = { "_*" },
  }
  -- `library = false`: the workspace is the library itself (luna doc @std).
  if opts.library == false then settings["workspace.library"] = nil end
  if opts.std_source then
    -- luna's own @std checked: its sources are the modules, no library.
    settings["workspace.library"] = nil
    settings["runtime.pluginArgs"] = { "--std-source=" .. opts.std_source }
    -- A part of it: the rest are library files (LuaLS reads them, never
    -- reports them), and the part's own files are the workspace's, so no
    -- module is defined twice.
    if opts.std_library then settings["workspace.library"] = { opts.std_source } end
  end
  -- @std.build is the build script's alone (the plugin rewrites its requires).
  if opts.build_script then
    local given = settings["runtime.pluginArgs"] or {}
    given[#given + 1] = "--build-script=" .. opts.build_script
    settings["runtime.pluginArgs"] = given
  end
  if opts.generated then
    local library = settings["workspace.library"] or {}
    library[#library + 1] = opts.generated
    settings["workspace.library"] = library
    local paths = { "?.lua" }
    for _, path in ipairs(settings["runtime.path"]) do paths[#paths + 1] = path end
    settings["runtime.path"] = paths
  end
  -- The locked dependencies (`<root>/.luna/deps/<package>`): each a library, found by `?.lua`
  -- and `?/init.lua`; LuaLS reads library files and never reports them.
  if opts.libraries and #opts.libraries > 0 then
    local library = settings["workspace.library"] or {}
    for _, dir in ipairs(opts.libraries) do library[#library + 1] = dir end
    settings["workspace.library"] = library
    local paths = {}
    local have = {}
    for _, path in ipairs({ "?.lua", "?/init.lua" }) do
      paths[#paths + 1] = path
      have[path] = true
    end
    for _, path in ipairs(settings["runtime.path"]) do
      if not have[path] then paths[#paths + 1] = path end
    end
    settings["runtime.path"] = paths
  end
  if opts.globals and #opts.globals > 0 then settings["diagnostics.globals"] = opts.globals end
  if opts.ignore and #opts.ignore > 0 then settings["workspace.ignoreDir"] = opts.ignore end
  if opts.statuses then settings["diagnostics.neededFileStatus"] = opts.statuses end
  -- @std.template's files: Lua to LuaLS, the plugin gives it their chunk.
  if opts.templates then settings["files.associations"] = { ["*.lt"] = "lua" } end
  return settings
end

-- A value as text with its keys sorted: the same settings give the same
-- text whatever the order pairs() walks them in.
local function canonical(value)
  if type(value) ~= "table" then return json.encode(value) end
  local keys = {}
  for k in pairs(value) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local parts = {}
  for _, k in ipairs(keys) do parts[#parts + 1] = json.encode(tostring(k)) .. ":" .. canonical(value[k]) end
  return "{" .. table.concat(parts, ",") .. "}"
end

-- Whether a directory's name is one of `ignore`'s patterns that name a
-- directory alone (`build`, `.*`): the cache key skips it as LuaLS does.
-- Other patterns are not skipped: they only add inputs to the key.
local function ignored(name, depth, ignore)
  for _, pattern in ipairs(ignore or {}) do
    if pattern == name or (pattern == "/" .. name and depth == 1)
      or (pattern == ".*" and name:sub(1, 1) == ".") then
      return true
    end
  end
  return false
end

-- The Lua files of a directory a check reads (and its .luarc.json), as
-- LuaLS skips them: nil when the walk fails.
local function directory_files(dir, ignore)
  local list = {}
  -- Links are followed (their targets are read), as LuaLS reads them.
  for entry in fs.walk(dir, { follow = true }) do
    if entry.err then return nil end
    if entry.type == "dir" and ignored(entry.name, entry.depth, ignore) then
      entry:skip()
    elseif entry.type == "file" and (entry.name:match("%.lua$") or entry.name:match("^%.luarc%.jsonc?$")) then
      list[#list + 1] = entry.path
    end
  end
  return list
end

-- What the check of one file reads: the file, the modules it requires
-- (literal requires, followed as `luna run` finds them through `paths`,
-- relative to `dir`) and the directory's .luarc.json. Nil when `paths`
-- reaches outside `dir`: then the whole directory is checked.
local function file_closure(file, dir, paths)
  for _, p in ipairs(paths) do
    if p:find("..", 1, true) or p:sub(1, 1) == "/" then return nil end
  end
  local list, seen, queue = {}, { [file] = true }, { file }
  while #queue > 0 do
    local current = table.remove(queue, 1)
    list[#list + 1] = current
    local text = fs.read(current)
    local compiled = text and internal.compile(text, "@" .. current)
    for _, required in ipairs(type(compiled) == "table" and compiled.requires or {}) do
      local name = required.name
      if not name:match("^@?std%.") and not name:find("..", 1, true) then
        local relative = name:gsub("%.", "/"):gsub("%%", "%%%%")
        for _, p in ipairs(paths) do
          local candidate = dir .. "/" .. p:gsub("%?", relative)
          if fs.is_file(candidate) then
            if not seen[candidate] then
              seen[candidate] = true
              queue[#queue + 1] = candidate
            end
            break
          end
        end
      end
    end
  end
  for _, name in ipairs({ ".luarc.json", ".luarc.jsonc" }) do
    if fs.is_file(dir .. "/" .. name) then list[#list + 1] = dir .. "/" .. name end
  end
  return list
end

-- The cache key of a check: luna and LuaLS (their files' sizes and
-- mtimes, as luna build's cache does for the runtime), the settings, the
-- language, the directory, and the content of every file the check reads.
local function cache_key(home, dir, files, settings, locale, kind)
  local exe = fs.stat(internal.self_exe())
  if not exe then return nil end
  local parts = { kind or "luna-lint-2", version_of(home), locale, canonical(settings), exe.size .. ":" .. exe.mtime, dir }
  for entry in fs.walk(home .. "/luna") do
    local info = entry.type == "file" and fs.stat(entry.path)
    if info then parts[#parts + 1] = entry.path .. ":" .. info.size .. ":" .. info.mtime end
  end
  local sorted = { unpack(files) }
  table.sort(sorted)
  for _, file in ipairs(sorted) do
    local text = fs.read(file)
    if not text then return nil end
    parts[#parts + 1] = file
    parts[#parts + 1] = text
  end
  return internal.sha256(table.concat(parts, "\0"))
end

-- Whether a decoded report has the shape LuaLS writes: uri -> list of
-- diagnostics with a range, a code and a message.
local function well_formed(decoded)
  if type(decoded) ~= "table" or decoded[1] ~= nil then return false end
  for uri, list in pairs(decoded) do
    if type(uri) ~= "string" or type(list) ~= "table" then return false end
    for _, d in ipairs(list) do
      if type(d) ~= "table" or type(d.range) ~= "table" or type(d.range.start) ~= "table"
        or type(d.range["end"]) ~= "table" or type(d.message) ~= "string" then
        return false
      end
    end
  end
  return true
end

-- At most this many reports stay in the cache: the oldest go first.
local CACHE_KEEP = 256

local function prune(dir)
  local list = {}
  for _, name in ipairs(fs.list(dir) or {}) do
    local file = dir .. "/" .. name
    local info = (name:match("^lint%-%x+%.json$") or name:match("^doc%-%x+%.json$") or name:match("^model%-%x+%.lua$"))
      and fs.stat(file)
    if info then list[#list + 1] = { file = file, mtime = info.mtime } end
  end
  if #list <= CACHE_KEEP then return end
  table.sort(list, function(a, b) return a.mtime > b.mtime end)
  for i = CACHE_KEEP + 1, #list do fs.remove(list[i].file) end
end

local function from_uri(uri)
  local path = uri:gsub("^file://", ""):gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  -- (Windows: `file:///d%3A/a/b` is the path `D:/a/b`; LuaLS writes the drive in lower case)
  local drive, rest = path:match("^/(%a):(/.*)$")
  if drive then path = drive:upper() .. ":" .. rest end
  return path
end

-- The last line with text in a process's output.
local function last_line(result)
  -- (LUNA_DEBUG_LUALS: everything the run printed, to see what a LuaLS that fails says)
  if os.getenv("LUNA_DEBUG_LUALS") then
    return "\n" .. ((result.stderr or "") .. "\n" .. (result.stdout or "")):sub(1, 6000)
  end
  local last
  for line in ((result.stderr or "") .. "\n" .. (result.stdout or "")):gmatch("[^\n]+") do
    if line:find("%S") then last = line end
  end
  return last or ""
end

-- LuaLS's report (uri -> diagnostics) as luna's list, sorted by file and
-- line: only `only`'s when it is a file, or the files under `under`.
local function report(decoded, only, under)
  local diagnostics = {}
  for uri, list in pairs(decoded) do
    local file = from_uri(uri)
    if (not only or file == only) and (not under or file:sub(1, #under + 1) == under .. "/") then
      for _, d in ipairs(list) do
        diagnostics[#diagnostics + 1] = {
          file = file,
          line = d.range.start.line + 1,
          column = d.range.start.character + 1,
          end_line = d.range["end"].line + 1,
          end_column = d.range["end"].character,
          code = d.code,
          severity = d.severity,
          message = d.message,
          fix = type(d.data) == "table" and type(d.data.fix) == "string"
            and d.data.fix or nil,
          fix_text = type(d.data) == "table" and type(d.data.text) == "string" and d.data.text or nil,
        }
        -- A fix that adds lines above a line (luna doc's annotations).
        local data = type(d.data) == "table" and d.data or {}
        if type(data.insert) == "string" and type(data.line) == "number" then
          local item = diagnostics[#diagnostics]
          item.fix_insert, item.fix_line, item.fix_order = data.insert, data.line + 1, tonumber(data.order) or 0
        end
      end
    end
  end
  table.sort(diagnostics, function(a, b)
    if a.file ~= b.file then return a.file < b.file end
    if a.line ~= b.line then return a.line < b.line end
    return a.column < b.column
  end)
  return diagnostics
end

---The diagnostics of `path` (a directory: every Lua file under it; a
---file: that file, with its directory's modules), sorted by file and
---line: `{file, line, column, end_line, end_column, code, severity, message,
---fix}` (lines and columns from 1, columns in UTF-16 units as LSP's; `fix`:
---the text that replaces the range, when the lint gives one); nil and a message when LuaLS cannot run or its report cannot
---be read. A check of unchanged files with the same settings reads the
---cached report and starts no LuaLS (`cache = false`: always run it). For
---a file, `closure = true` also reports the modules it requires. `root`:
---the project's root, the workspace for any path below it.
---@param path string
---@param opts? {paths?: string[], globals?: string[], ignore?: string[], statuses?: table<string, string>, timeout?: number, locale?: string, cache?: boolean, closure?: boolean, root?: string} the settings (see `luals.settings`), `timeout`: seconds (default 600), `locale`: LuaLS's language for its messages (en-us, es-419, pt-br…)
---@return table[]? diagnostics
---@return string? message
function luals.check(path, opts)
  opts = opts or {}
  local home, err = luals.home()
  if not home then return nil, err end
  local absolute = fs.absolute(path)
  local info = absolute and fs.stat(absolute)
  if not info then return nil, t("cannot read {path}", { path = path }) end
  local dir, only = absolute, nil
  if info.type ~= "dir" then
    dir, only = absolute:match("^(.*)/[^/]*$"), absolute
  end
  -- `root` (a project's): the workspace, so modules are found from it
  -- (`src/?.lua`) wherever the checked path is; a directory below it
  -- keeps only its own files.
  local under
  local root = opts.root and fs.absolute(opts.root)
  if root and (dir == root or dir:sub(1, #root + 1) == root .. "/") then
    if not only and dir ~= root then under = dir end
    dir = root
  end
  local settings = luals.settings(home, opts)
  local locale = opts.locale or "en-us"
  -- One file: LuaLS checks every file of its workspace, so the workspace
  -- is a copy of what the file reads, not its whole directory (the
  -- repository's root, say).
  -- (A part of @std is checked where it is: its files are in the library
  -- too, and a copy would define every type twice.)
  local files = only and not opts.std_library and file_closure(only, dir, settings["runtime.path"])
  local copied = files ~= nil
  files = files or directory_files(dir, settings["workspace.ignoreDir"])
  -- What the check reads: the library's files too (the rest of @std).
  local read = files
  if opts.std_library and files then
    read = { unpack(files) }
    local library = directory_files(opts.std_source, settings["workspace.ignoreDir"])
    local have = {}
    for _, file in ipairs(read) do have[file] = true end
    for _, file in ipairs(library or {}) do
      if not have[file] then read[#read + 1] = file end
    end
    if not library then read = nil end
  end
  -- The generated modules are the library's: their content is an input too.
  if opts.generated and read then
    read = { unpack(read) }
    for _, file in ipairs(directory_files(opts.generated, {}) or {}) do read[#read + 1] = file end
  end
  -- The dependencies' files are inputs too.
  if opts.libraries and read then
    read = { unpack(read) }
    for _, dir in ipairs(opts.libraries) do
      for _, file in ipairs(directory_files(dir, {}) or {}) do read[#read + 1] = file end
    end
  end
  local outside = false
  for _, p in ipairs(settings["runtime.path"]) do
    if p:find("..", 1, true) then outside = true end
  end
  local cache = require("luna.cmd.build.runtime").cache_dir()
  local key = opts.cache ~= false and cache and read and not outside and cache_key(home, dir, read, settings, locale)
  local cached = key and cache .. "/luals/lint-" .. key .. ".json"
  local decoded = cached and fs.is_file(cached) and json.decode(fs.read(cached) or "")
  -- `closure`: the diagnostics of every file the check read (the file's
  -- modules too), not only the file's.
  local keep = not (copied and opts.closure) and only or nil
  if decoded and well_formed(decoded) then return report(decoded, keep, under) end

  local run, meta = workspace(home)
  if not run then return nil, meta end
  -- LuaLS names files by their real path: so must the copies' directory.
  run = fs.realpath(run) or run
  local config = run .. "/config.json"
  local ok, write_err = fs.write(config, json.encode(settings))
  if not ok then
    fs.remove(run, { recursive = true })
    return nil, write_err
  end
  local checked = dir
  if copied then
    checked = run .. "/workspace"
    for _, file in ipairs(files --[[@as string[] ]]) do
      local copy = checked .. file:sub(#dir + 1)
      local text = fs.read(file)
      local made, copy_err = text and fs.write(copy, text, { parents = true })
      if not made then
        fs.remove(run, { recursive = true })
        return nil, copy_err or t("cannot read {path}", { path = file })
      end
    end
  end
  local result, run_err = process.run({ binary(home), "--check=" .. checked,
      "--check_format=json", "--checklevel=Hint", "--configpath=" .. config,
      "--logpath=" .. run, "--metapath=" .. meta, "--locale=" .. locale },
    { timeout = opts.timeout or 600, env = own_temp(run) })
  local text = fs.read(run .. "/check.json")
  fs.remove(run, { recursive = true })
  if not result then return nil, run_err end
  if result.timed_out then
    return nil, t("LuaLS did not finish in {seconds} s", { seconds = opts.timeout or 600 })
  end
  -- --check exits 1 when it found problems, 0 when it found none.
  if not text or (result.code ~= 0 and result.code ~= 1) then
    return nil, t("LuaLS failed (exit code {code}): {output}", {
      code = tostring(result.code),
      output = last_line(result),
    })
  end
  local decode_err
  decoded, decode_err = json.decode(text)
  if type(decoded) ~= "table" or not well_formed(decoded) then
    return nil, t("LuaLS's report cannot be read: {message}", { message = tostring(decode_err) })
  end
  if copied then
    -- The copies' names back to the files'.
    local renamed = {}
    for uri, list in pairs(decoded) do
      local file = from_uri(uri)
      if file:sub(1, #checked + 1) == checked .. "/" then file = dir .. file:sub(#checked + 1) end
      renamed["file://" .. (file:find("^%a:") and "/" or "") .. file:gsub("%%", "%%25")] = list
    end
    decoded, text = renamed, json.encode(renamed)
  end
  -- Written atomically: a check running at the same time reads the
  -- whole report or none. A cache that cannot be written is no error.
  if cached then
    local _ = fs.write(cached, text, { atomic = true })
    prune(cache .. "/luals")
  end
  return report(decoded, keep, under)
end

-- `script` as LuaLS's `docScriptPath` for documenting `dir`: LuaLS joins
-- it to `dir`'s absolute path as a string, so a script elsewhere climbs
-- to the root first.
local function doc_script_path(dir, script)
  -- (Windows: nothing climbs from one drive to another, so a script on another drive than `dir` is copied, named
  -- by its content, to the temporary directory when that is `dir`'s drive)
  local dir_drive, script_drive = dir:match("^(%a):"), script:match("^(%a):")
  if dir_drive and script_drive and dir_drive:lower() ~= script_drive:lower() then
    local text = fs.read(script)
    local temp = require("@std.env").temp_dir()
    if text and temp and temp:match("^(%a):"):lower() == dir_drive:lower() then
      local copy = temp .. "/luna-doc-" .. internal.sha256(text):sub(1, 16) .. ".lua"
      if fs.read(copy) ~= text then fs.write(copy, text, { atomic = true }) end
      script = copy
    end
  end
  local depth = select(2, dir:gsub("/[^/]+", ""))
  -- (Windows: the drive is the one of `dir`, and what climbs stops at its root)
  local plain = script:gsub("^%a:", ""):gsub("^/", "")
  return "/" .. ("../"):rep(depth) .. plain
end

---The cache key of `luals.doc(dir, opts)`'s report (what it depends on:
---luna, LuaLS, the settings, the content of every file it reads), or nil
---without a cache. Cheap: nothing is run or decoded. luna doc keys its
---built model by it.
---@param dir string an absolute directory
---@param opts? table as `luals.doc`'s
---@return string? key
function luals.doc_key(dir, opts)
  opts = opts or {}
  if opts.cache == false then return nil end
  local home = luals.home()
  local cache = home and require("luna.cmd.build.runtime").cache_dir()
  if not cache then return nil end
  dir = fs.realpath(dir) or dir
  local settings = luals.settings(home, opts)
  settings["docScriptPath"] = doc_script_path(dir, home .. "/luna/doc.lua")
  local files = directory_files(dir, settings["workspace.ignoreDir"])
  return files and cache_key(home, dir, files, settings, opts.locale or "en-us", "luna-doc-1") or nil
end

---The file of a built model in luna's cache (named by a hash of what it
---depends on), and a function that stores text there atomically and
---prunes the cache; nil without a cache.
---@param key string
---@return string? path
---@return fun(text: string)? store
function luals.model_file(key)
  local cache = require("luna.cmd.build.runtime").cache_dir()
  if not cache then return nil end
  local path = cache .. "/luals/model-" .. key .. ".lua"
  return path, function(text)
    local _ = fs.mkdir(cache .. "/luals", { parents = true })
    _ = fs.write(path, text, { atomic = true })
    prune(cache .. "/luals")
  end
end

---luna doc's raw model of `dir` (internals/specs/luna-doc.md): LuaLS's `--doc`
---with luna's settings (`opts`, as `luals.settings`) and luna's export
---script (luna/doc.lua), which writes each module's value, types and
---lines. nil and a message when LuaLS cannot run or its output cannot be
---read.
---@param dir string an absolute directory
---@param opts? table luals.settings' options, and `timeout`, `locale`
---@return table? raw `{raw = 1, root, modules}`
---@return string? message
function luals.doc(dir, opts)
  opts = opts or {}
  local home, err = luals.home()
  if not home then return nil, err end
  local run, meta = workspace(home, true)
  if not run then return nil, meta end
  run = fs.realpath(run) or run
  dir = fs.realpath(dir) or dir
  local settings = luals.settings(home, opts)
  settings["docScriptPath"] = doc_script_path(dir, home .. "/luna/doc.lua")
  -- Cached by the content of every file LuaLS reads, as luna lint's
  -- checks are (`cache = false`: always run it).
  local cache = require("luna.cmd.build.runtime").cache_dir()
  local files = opts.cache ~= false and cache and directory_files(dir, settings["workspace.ignoreDir"])
  local key = files and cache_key(home, dir, files, settings, opts.locale or "en-us", "luna-doc-1")
  local cached = key and cache .. "/luals/doc-" .. key .. ".json"
  local hit = cached and fs.read(cached)
  local decoded_hit = hit and json.decode(hit)
  if type(decoded_hit) == "table" and decoded_hit.raw == 1 and type(decoded_hit.modules) == "table" then
    fs.remove(run, { recursive = true })
    return decoded_hit
  end
  local config = run .. "/config.json"
  local ok, write_err = fs.write(config, json.encode(settings))
  if not ok then
    fs.remove(run, { recursive = true })
    return nil, write_err
  end
  local result, run_err = process.run({ binary(home), "--doc=" .. dir, "--doc_out_path=" .. run,
    "--configpath=" .. config, "--logpath=" .. run, "--metapath=" .. meta, "--locale=" .. (opts.locale or "en-us"),
    "--trust_all_plugins=true" }, { timeout = opts.timeout or 600, env = own_temp(run) })
  local text = fs.read(run .. "/luna-doc.json")
  fs.remove(run, { recursive = true })
  if not result then return nil, run_err end
  if result.timed_out then
    return nil, t("LuaLS did not finish in {seconds} s", { seconds = opts.timeout or 600 })
  end
  if not text then
    return nil,
      t("LuaLS failed (exit code {code}): {output}", { code = tostring(result.code), output = last_line(result) })
  end
  local decoded, decode_err = json.decode(text)
  if type(decoded) ~= "table" or decoded.raw ~= 1 or type(decoded.modules) ~= "table" then
    return nil, t("LuaLS's report cannot be read: {message}", { message = tostring(decode_err or "raw model") })
  end
  if cached then
    local _ = fs.write(cached, text, { atomic = true })
  end
  return decoded
end

---Starts LuaLS as a language server (luna lsp) with `settings`
---(`luals.settings`'), written to a file of a fresh directory of luna's
---cache that LuaLS reads and watches (`--configpath`): `{child, dir,
---config}`, the child's stdin and stdout piped; nil and a message when it
---cannot start. The caller removes `dir` when the server ends.
---@param settings table
---@param opts? {locale?: string} LuaLS's language (en-us, es-419…)
---@return {child: std.process.child, dir: string, config: string}? server
---@return string? message
function luals.serve(settings, opts)
  local home, err = luals.home()
  if not home then return nil, err end
  local run, meta = workspace(home)
  if not run then return nil, meta end
  run = fs.realpath(run) or run
  -- (the settings file in a directory of its own: LuaLS watches that directory, and its logs, written in `run`, would
  -- otherwise be a file event for every line, each one logged again at debug level)
  local config = run .. "/settings/config.json"
  local ok, write_err = fs.write(config, json.encode(settings), { parents = true })
  if not ok then
    fs.remove(run, { recursive = true })
    return nil, write_err
  end
  -- (Windows: LuaLS matches the settings file against the path its watcher reports, which has backslashes)
  local watched = package.config:sub(1, 1) == "\\" and config:gsub("/", "\\") or config
  local argv = { binary(home), "--configpath=" .. watched,
    "--logpath=" .. run, "--metapath=" .. meta, "--locale=" .. (opts and opts.locale or "en-us"),
    -- The plugin is luna's own (the settings file names it over any
    -- .luarc.json): LuaLS would ask the editor to trust it, every session.
    "--trust_all_plugins=true" }
  -- LUNA_LUALS_LOG: the level of LuaLS's own logs (`<run>/*.log`), to see what it did (the tests of luna lsp
  -- ask for debug: its file events, what it published). At debug and trace it also logs every message it reads and
  -- writes (`--rpclog`), so a log tells a message LuaLS never had from one it had and did not answer.
  local level = os.getenv("LUNA_LUALS_LOG")
  if level == "trace" or level == "debug" or level == "info" or level == "warn" or level == "error" then
    argv[#argv + 1] = "--loglevel=" .. level
    if level == "trace" or level == "debug" then argv[#argv + 1] = "--rpclog=true" end
  end
  local child, spawn_err = process.spawn(argv,
    { stdin = "pipe", stdout = "pipe", stderr = "null", env = own_temp(run) })
  if not child then
    fs.remove(run, { recursive = true })
    return nil, spawn_err
  end
  return { child = child, dir = run, config = config }
end

---Runs one of luna's scripts inside LuaLS (its Lua 5.5 with bee.lua,
---lpeglabel and code_format), with `args` in `...`.
---@param script string
---@param args? string[]
---@return table? result `process.run`'s
---@return string? message
function luals.run_script(script, args)
  local home, err = luals.home()
  if not home then return nil, err end
  local argv = { binary(home), script }
  for _, a in ipairs(args or {}) do argv[#argv + 1] = a end
  local temp = package.config:sub(1, 1) == "\\" and fs.temp_dir({ prefix = "luna-luals-" }) or nil
  local result, run_err = process.run(argv, { env = temp and own_temp(temp) or nil })
  if temp then fs.remove(temp, { recursive = true }) end
  return result, run_err
end

return luals
