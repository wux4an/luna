-- build.lua, from the command's side (internals/specs/build-script.md): finds
-- the script, runs it in a child luna (luna.cmd.build.child) and hands
-- back what it generated. luna build, luna run and luna test call `run`
-- before they build.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local inputs = require("luna.cmd.build.inputs")
local permissions = require("luna.cmd.build.permissions")
local results = require("luna.cmd.build.results")
local runtime = require("luna.cmd.build.runtime")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local script = {}

script.DEFAULT = "build.lua"

-- The format of results.lua: another one is rerun, never read.
local RESULTS_VERSION = 2

---The project's build script: `[build] script`, or build.lua when it
---exists; nil when the project has none (`script = false`, or no file).
---@param project table the loaded Luna.toml
---@return string? path absolute
---@return string? message
---@return string? code
function script.path(project)
  local setting = project.build.script
  if setting == false then return nil end
  if setting == nil then
    local default = project.root .. "/" .. script.DEFAULT
    return fs.is_file(default) and default or nil
  end
  local path = project.root .. "/" .. setting
  if not fs.is_file(path) then
    return nil, t("the build script {path} does not exist", { path = setting }), "E1105"
  end
  return path
end

-- The platform table of a triple.
local function platform(triple)
  local os_name = triple:find("windows", 1, true) and "windows" or triple:find("darwin", 1, true) and "macos" or "linux"
  return { os = os_name, arch = triple:match("^[^-]+"), triple = triple }
end

-- The latest SOURCE_DATE_EPOCH: 9999-12-31T23:59:59Z, the last second `os.date`
-- gives a four-digit year for.
local MAX_EPOCH = 253402300799

---The epoch of the command's SOURCE_DATE_EPOCH: nil when it is unset or
---empty, else the whole number of seconds it holds as plain digits (no
---sign, no fraction, no exponent, no `0x`), written without leading zeros.
---@param value string?
---@return string? epoch
---@return string? problem
local function epoch_of(value)
  if value == nil or value == "" then return nil end
  if not value:match("^%d+$") or #value > 12 or tonumber(value) > MAX_EPOCH then
    return nil, t("SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)",
      { max = MAX_EPOCH, value = require("luna.cmd.build.permissions").show(value) })
  end
  return ("%d"):format(tonumber(value))
end

-- The variables that keep the child's messages in the user's language and
-- colours; everything else stays out.
local PASSED = { "LUNA_LANG", "LANG", "LC_ALL", "LC_MESSAGES", "NO_COLOR", "TERM", "COLORTERM" }

-- The variables of the command that the child may need, which it keeps to
-- itself (the script cannot see its own process's environment): the ones
-- granted ahead, PATH to find a program granted to run, and all of them when
-- everything is granted or a prompt may ask.
local function visible_env(host_env, grants)
  local tty = require("@std.tty")
  local everything = grants.all or grants.env == true or grants.run == true
    or (not grants.no_prompt and tty.is_terminal(io.stdin) and tty.is_terminal(io.stderr))
  -- Windows names of variables are case-insensitive (`Path` is PATH): the script's PATH is always PATH, and a
  -- granted name is kept as the script wrote it.
  local windows = permissions.is_windows()
  local function key(name)
    return windows and name:upper() or name
  end
  local wanted = { PATH = "PATH" }
  if not everything then
    for _, name in ipairs(grants.env) do wanted[key(name)] = name end
  end
  local seen = {}
  for name, value in pairs(host_env) do
    if key(name) == "PATH" then seen.PATH = value end
    if everything then
      seen[name] = value
    elseif wanted[key(name)] then
      seen[wanted[key(name)]] = value
    end
  end
  return seen
end

-- "build.lua:12: text" with the script's path as the user sees it.
local function shown(message, project, path)
  local relative = path:sub(#project.root + 2)
  local prefix = relative .. ":"
  if message:sub(1, #prefix) == prefix then
    return require("luna.cmd.lib.paths").from_cwd(path) .. ":" .. message:sub(#prefix + 1)
  end
  return message
end

-- A generated module with the name of one the sources have would shadow it
-- in `luna run` and clash in a binary: refused, whichever finds it.
local function check_clashes(project, run)
  if not project.build.entry then return end
  local entry = project.root .. "/" .. project.build.entry
  local names = {}
  for _, module in ipairs(run.modules) do names[#names + 1] = module.name end
  for _, native in ipairs(run.natives or {}) do names[#names + 1] = native.name end
  for _, name in ipairs(names) do
    local module = { name = name }
    local relative = module.name:gsub("%.", "/")
    for _, template in ipairs(require("luna.cmd.build.resolve").templates(entry)) do
      local file = template:gsub("%?", relative)
      if fs.is_file(file) then
        ui.fail("build", t("the module {name} is generated by build.lua and is also a source file: {path}", {
          name = module.name, path = require("luna.cmd.lib.paths").from_cwd(file) }), "E1104")
      end
    end
  end
end

-- What the editor reads (internals/specs/build-script.md): the last run's
-- modules and files in <root>/.luna/build/, as lint, doc and lsp expect.
local function editor_copy(project, run)
  local base = project.root .. "/.luna/build"
  -- Never through a link: `.luna` or `.luna/build` that leads elsewhere is
  -- not emptied or written (the project may not be the user's own).
  local link = require("luna.cmd.lib.paths").link_in(project.root, ".luna/build")
  if link then
    ui.warn(t("the editor's copy of what build.lua made is not written: {path} is a link or not a directory",
      { path = require("luna.cmd.lib.paths").from_cwd(link) }), "W1102")
    return
  end
  fs.remove(base, { recursive = true })
  for _, module in ipairs(run.modules) do
    local source = fs.read(module.file)
    local target = ("%s/modules/%s.lua"):format(base, (module.name:gsub("%.", "/")))
    if not source or not fs.write(target, source, { parents = true }) then return end
  end
  for entry in fs.walk(run.files) do
    if entry.type == "file" then
      local relative = entry.path:sub(#run.files + 2)
      local content = fs.read(entry.path)
      if not content or not fs.write(base .. "/files/" .. relative, content, { parents = true }) then return end
    end
  end
end

---Where a project's script leaves what it made, for a target and a mode.
---@param cache string luna's cache directory
---@param project table the loaded Luna.toml
---@param triple string
---@param mode string
---@return string dir
function script.directory(cache, project, triple, mode)
  return ("%s/script/%s-%s-%s"):format(cache, internal.sha256(project.root):sub(1, 16), triple, mode)
end

---The results file of the last run of a project's script, for `luna run
-----watch` and `luna test --watch`: what to watch besides build.lua.
---@param project table the loaded Luna.toml
---@param triple string
---@param mode string
---@return string? path nil when luna has no cache directory
function script.results_file(project, triple, mode)
  local cache = runtime.cache_dir()
  return cache and script.directory(cache, project, triple, mode) .. "/results.lua" or nil
end

---The paths a watcher follows for the inputs of a run: each file, listing
---and kind of a path, and the directory a pattern starts in.
---@param run table the results of the run
---@param root string the project's root
---@return {path: string, recursive: boolean}[] paths
function script.watched(run, root)
  root = permissions.to_slash(root)
  local list = {}
  for _, input in ipairs(run.inputs or {}) do
    local kind, key = input[1], input[2]
    if kind == "file" or kind == "kind" or kind == "list" then
      list[#list + 1] = { path = key, recursive = false }
    elseif kind == "glob" then
      -- (a key is written with `/`, and it is absolute when it has a root: `/`, or a drive on Windows)
      local key_root, rest = permissions.split(key)
      local base = {}
      for part in rest:gmatch("[^/]+") do
        if part:find("[%*%?%[{\\]") then break end
        base[#base + 1] = part
      end
      local start
      if permissions.is_absolute(key) then
        start = key_root .. (rest:sub(1, 1) == "/" and "/" or "") .. table.concat(base, "/")
      else
        start = root .. "/" .. table.concat(base, "/")
      end
      start = start:gsub("/$", "")
      if start:match("^%a:$") then start = start .. "/" end
      -- A directory that is not there yet: the one above it sees it made.
      while start ~= "" and not fs.exists(start) do
        local up = start:match("^(.*)/[^/]*$") or ""
        if up:match("^%a:$") then up = up .. "/" end
        if up == start then break end
        start = up
      end
      list[#list + 1] = { path = start == "" and "/" or start, recursive = key:find("**", 1, true) ~= nil }
    end
  end
  return list
end

---Whether the results of an earlier run can be used again: it worked, for
---this luna, target, mode and [build], every file it generated is there and
---every input it read is what it was.
---@param run table? the earlier results
---@param context {luna: string, target: string, mode: string, config: string, root: string, env: table<string, string>, grants?: table}
---@return boolean current
---@return string? reason what changed
function script.current(run, context)
  if type(run) ~= "table" then return false, "no results" end
  if run.version ~= RESULTS_VERSION then return false, "version" end
  if not run.ok then return false, "failed" end
  for _, key in ipairs({ "luna", "target", "mode", "config" }) do
    if run[key] ~= context[key] then return false, key end
  end
  for _, module in ipairs(run.modules or {}) do
    if not fs.is_file(module.file) then return false, module.file end
  end
  for _, path in ipairs(run.file_paths or {}) do
    if not fs.is_file(run.files .. "/" .. path) then return false, path end
  end
  for _, native in ipairs(run.natives or {}) do
    for _, object in ipairs(native.objects) do
      if not fs.is_file(object) then return false, object end
    end
  end
  for _, install in ipairs(run.installs or {}) do
    if not fs.is_file(install.source) then return false, install.source end
  end
  for _, input in ipairs(run.inputs or {}) do
    if inputs.digest(input[1], input[2], context.root, context.env, context.grants) ~= input[3] then
      return false, input[1] .. ": " .. input[2]
    end
  end
  return true
end

---The project with its root written with `/` separators (on Windows `\` is one too): the paths of the
---script and its checks are built from it.
---@param project table
---@return table
local function rooted(project)
  local root = permissions.to_slash(project.root)
  if root == project.root then return project end
  return setmetatable({ root = root }, { __index = project })
end

---Runs the project's build script for a target and a mode, when it has one,
---and ends the command with its error when it fails.
---@param project table the loaded Luna.toml
---@param options {target: {triple: string}, mode: string, flags?: table} `flags`: the permission flags of the command
---@return {results: string, out: string, modules: {name: string, file: string}[], files: string}? run nil without a script
local function run_one(project, options)
  project = rooted(project)
  local path, path_err, path_code = script.path(project)
  if path_err then ui.fail("build", path_err, path_code) end
  if not path then return nil end

  local cache, cache_err, cache_code = runtime.cache_dir()
  -- `luna run` and `luna test` (debug) with nowhere to keep the results, as in a
  -- test with an empty environment: no script, and no error unless they need
  -- the cache for something else (a build asks for it again and fails).
  if not cache and options.mode == "debug" then return nil end
  if not cache then ui.fail("build", cache_err, cache_code) end
  local dir = script.directory(cache, project, options.target.triple, options.mode)
  -- A run writes into the one of two directories that the results at hand
  -- are not in: a program that loads a generated module late still finds it
  -- when another command runs the script again (two reruns in a row would
  -- reach it).
  local earlier = results.load(dir .. "/results.lua")
  local out = dir .. ((earlier and earlier.out == dir .. "/out-a") and "/out-b" or "/out-a")
  local ok, mkdir_err = fs.mkdir(out, { parents = true })
  if not ok then ui.fail("build", mkdir_err, "E0001") end

  local exe = fs.stat(internal.self_exe())
  local host_env = env.all()
  local epoch, epoch_problem = epoch_of(host_env.SOURCE_DATE_EPOCH)
  if epoch_problem then ui.fail("build", epoch_problem, "E1113") end
  local request = {
    version = RESULTS_VERSION,
    -- What a rerun depends on besides the inputs the script read.
    luna = exe and ("%d:%d"):format(exe.size, exe.mtime) or "?",
    -- (SOURCE_DATE_EPOCH: os.time() and __DATE__ are its value)
    config = internal.sha256(results.encode({
      build = project.build,
      package = project.package,
      epoch = epoch,
    })),
    root = project.root,
    prefix = internal.prefix(),
    script = path:sub(#project.root + 2),
    -- what a prompt calls the script: a dependency's is named
    dependency = options.dependency and true or nil,
    label = options.dependency and (options.dependency .. " (" .. path:sub(#project.root + 2) .. ")") or nil,
    out = out,
    cache = cache,
    results = dir .. "/results.lua",
    target = platform(options.target.triple),
    host = platform(internal.host_triple()),
    mode = options.mode,
    package = project.package,
    jobs = env.cpus(),
    -- The command's variables are not in the request (a file in the cache):
    -- the child gets the ones it may need as its own environment.
    env = { SOURCE_DATE_EPOCH = epoch },
    grants = require("luna.cmd.build.permissions").grants(options.dependency and {} or project.build.allow,
      options.flags or {}),
  }
  local current = script.current(results.load(request.results), {
    luna = request.luna,
    target = request.target.triple,
    mode = request.mode,
    config = request.config,
    root = project.root,
    env = host_env,
    grants = request.grants,
  })
  if current then
    local run = results.load(request.results)
    run.results = request.results
    if not options.dependency then
      check_clashes(project, run)
      editor_copy(project, run)
    end
    return run
  end
  -- (a file of 0600 is the Unix way; Windows has no such modes)
  local mode = not permissions.is_windows() and "600" or nil
  local saved, save_err = results.save(dir .. "/request.lua", request, mode)
  if not saved then ui.fail("build", save_err, "E0001") end
  fs.remove(request.results)

  local vars = {}
  for _, name in ipairs(PASSED) do vars[name] = os.getenv(name) end
  for _, name in ipairs(permissions.system_names()) do vars[name] = os.getenv(name) end
  for name, value in pairs(visible_env(host_env, request.grants)) do vars[inputs.ENV_PREFIX .. name] = value end
  io.stdout:flush()
  io.stderr:flush()
  local child, spawn_err = process.spawn({ internal.self_exe(), "build", "--script", dir .. "/request.lua" }, {
    cwd = project.root,
    clear_env = true,
    env = vars,
    stdin = "inherit",
    stdout = "inherit",
    stderr = "inherit",
  })
  if not child then
    fs.remove(dir .. "/request.lua")
    ui.fail("build", spawn_err, "E0002")
  end
  local result, wait_err = child:wait()
  fs.remove(dir .. "/request.lua")
  if not result then ui.fail("build", wait_err, "E0002") end

  local run = results.load(request.results)
  if not run then
    local how = result.code and t("exit code {code}", { code = result.code })
      or t("signal {signal}", { signal = result.signal })
    ui.fail("build", t("{script} ended before it finished ({how})", { script = request.script, how = how }), "E1101")
  end
  for _, warning in ipairs(run.warnings or {}) do
    ui.warn(shown(warning, project, path), "W1101")
  end
  if not run.ok then
    ui.fail("build", shown(run.error.message, project, path), run.error.code)
  end
  run.results = request.results
  if not options.dependency then
    check_clashes(project, run)
    editor_copy(project, run)
  end
  return run
end

---Runs the build scripts of the project's dependencies, then the project's own, for a target and a
---mode, and ends the command with the error of whichever fails.
---@param project table the loaded Luna.toml
---@param options {target: {triple: string}, mode: string, flags?: table, dependency?: string}
---@return {results: string, out: string, modules: {name: string, file: string}[], files: string}? run nil without any script
function script.run(project, options)
  project = rooted(project)
  if options.dependency then return run_one(project, options) end
  local own = run_one(project, options)
  return require("luna.cmd.deps.scripts").merge(project, own, options, run_one)
end

return script
