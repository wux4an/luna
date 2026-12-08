-- What build.lua does with programs and files that are not C
-- (internals/specs/build-script.md): `build.run`, `build.fetch` and
-- `build.install`. The script's process does the work (it is luna), under the
-- permissions of the request: a program the script built, luna itself, or a
-- host program granted by `run:<name>`; a download needs `net`.
local fs = require("@std.fs")
local process = require("@std.process")
local permissions = require("luna.cmd.build.permissions")
local specs = require("luna.cmd.build.spec")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local tools = {}

local inside = permissions.inside

---The directories of a PATH value, in order: separated by `:`, or by `;` on Windows.
---@param value string?
---@param windows? boolean
---@return string[]
function tools.path_dirs(value, windows)
  if windows == nil then windows = permissions.is_windows() end
  local pattern = windows and "[^;]+" or "[^:]+"
  local dirs = {}
  for dir in (value or ""):gmatch(pattern) do dirs[#dirs + 1] = dir end
  return dirs
end

---The file names a program of PATH may have: its name, and `name.exe` on Windows (unless it has one).
---@param name string
---@param windows? boolean
---@return string[]
function tools.exe_names(name, windows)
  if windows == nil then windows = permissions.is_windows() end
  if not windows or name:lower():match("%.exe$") then return { name } end
  return { name, name .. ".exe" }
end

---Creates the tools of a request: `run`, `fetch` and `install` (see the file's head).
---@param request table the request of the run
---@param host table the collector (child.lua) with `where`, `record`, `permissions`, `input`
---@param compile table the C part (`built`)
---@return table api run, fetch, install
function tools.new(request, host, compile)
  local api = {}
  local work = request.out .. "/work"

  local function wrong(text)
    error(("%s: %s"):format(host.where(), text), 0)
  end

  local function coded(code, message)
    error({ code = code, message = message, text = host.where() .. ": " .. message }, 0)
  end

  -- A copy of a list of strings (the script's own is read once, here).
  local function strings(call, list)
    if list == nil then return {} end
    local copy = specs.list(list)
    if not copy then wrong(t("{call}: {field} is a list of strings", { call = call, field = "args" })) end
    return copy
  end

  local root = permissions.to_slash(request.root)

  -- A program of the host's PATH (the request's copy of it).
  local function on_path(name)
    for _, dir in ipairs(tools.path_dirs(request.env.PATH)) do
      dir = permissions.to_slash(dir)
      if permissions.is_absolute(dir) then
        for _, file in ipairs(tools.exe_names(name)) do
          if fs.is_file(dir .. "/" .. file) then return dir .. "/" .. file end
        end
      end
    end
  end

  ---Runs a program; returns `{code, stdout, stderr}`, or `nil, message, code`.
  ---@param program string
  ---@param args? string[]
  ---@param options? {inputs?: string[], cwd?: string}
  function api.run(program, args, options)
    if type(program) ~= "string" then
      wrong(t("build.run runs luna, a program this script built, or a program granted by run:<name>"))
    end
    if program:find("%c") then wrong(t("a name has no control characters")) end
    args = strings("build.run", args)
    local opts = {}
    if options ~= nil then
      opts = specs.take(options, { inputs = "list", cwd = "scalar" })
      if not opts then wrong(t("build.run takes its options as a table")) end
    end
    local exe, vars = nil, { LUNA_LANG = os.getenv("LUNA_LANG") }
    for _, name in ipairs(permissions.system_names()) do vars[name] = os.getenv(name) end
    -- Any program runs with the user's rights, outside the sandbox (a
    -- luna that runs a script, a compiler that writes where it is told):
    -- luna and the ones the script built are permissions like any other.
    if program == "luna" or compile.built(program) then
      local name = program == "luna" and "luna" or permissions.program_name(permissions.base(program))
      local allowed, message = host.permissions.check("run", name, "build.run()")
      if not allowed then return nil, message, "permission" end
      exe = program == "luna" and internal.self_exe() or program
    elseif permissions.bare(program) then
      local allowed, message = host.permissions.check("run", program, "build.run()")
      if not allowed then return nil, message, "permission" end
      exe = on_path(program)
      if not exe then
        return nil,
          t("{program} is not on PATH", { program = require("luna.cmd.build.permissions").show(program) }), "not_found"
      end
      vars.PATH = request.env.PATH
    else
      wrong(t("build.run runs luna, a program this script built, or a program granted by run:<name>"))
    end
    if opts.inputs == specs.INVALID then
      wrong(t("{call}: {field} is a list of strings", { call = "build.run", field = "args" }))
    end
    for _, path in ipairs(opts.inputs or {}) do host.input(path) end
    local cwd = root
    if opts.cwd ~= nil then
      if type(opts.cwd) ~= "string" then wrong(t("build.run: cwd is a directory of the project or build.out")) end
      cwd = permissions.is_absolute(opts.cwd) and permissions.to_slash(opts.cwd) or root .. "/" .. opts.cwd
      local real = host.canonical(cwd)
      if not (inside(real, host.canonical(root)) or inside(real, host.canonical(work))) then
        wrong(t("build.run: cwd is a directory of the project or build.out"))
      end
      cwd = real
    end
    local cmd = { exe }
    for _, word in ipairs(args) do cmd[#cmd + 1] = word end
    local result, err = process.run(cmd, { cwd = cwd, clear_env = true, env = vars, stdin = "null" })
    if not result then return nil, err, "invalid" end
    if not result.ok then
      local how = result.code and t("exit code {code}", { code = result.code }) or
        t("signal {signal}", { signal = result.signal })
      return nil,
        require("luna.cmd.build.permissions").show(program) ..
        ": " .. how .. (result.stderr ~= "" and ("\n" .. result.stderr) or ""), "exit"
    end
    return { code = result.code, stdout = result.stdout, stderr = result.stderr }
  end

  -- The bytes of a URL, or nil, message, code.
  local function download(url)
    local scheme = url:match("^(%a[%w+.-]*)://")
    if scheme == "file" then
      local path = url:sub(8)
      local real = host.canonical(path)
      local allowed, message = host.read_check(real, "build.fetch()", path)
      if not allowed then return nil, message, "permission" end
      local bytes, err, code = fs.read(real)
      return bytes, err, code
    elseif scheme == "http" or scheme == "https" then
      local allowed, message = host.permissions.check("net", nil, "build.fetch()")
      if not allowed then return nil, message, "permission" end
      local res, err, code = require("@std.http.client").fetch(url)
      if not res then return nil, err, code end
      if not res.ok then return nil, ("%s: HTTP %d"):format(url, res.status), "http" end
      return res:body()
    end
    wrong(t("build.fetch takes an http, https or file URL"))
  end

  local function replace_dir(from, to)
    fs.remove(to, { recursive = true })
    assert(fs.rename(from, to))
  end

  ---Downloads a file once into luna's cache, checked by its hash.
  ---@param spec {url: string, sha256: string, extract?: boolean|table}
  ---@return string? path
  function api.fetch(input)
    local spec = specs.take(input, { url = "scalar", sha256 = "scalar", extract = "keep" })
    if not spec or type(spec.url) ~= "string" or type(spec.sha256) ~= "string"
      or not spec.sha256:match("^%x+$") or #spec.sha256 ~= 64 then
      wrong(t("build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"))
    end
    if spec.extract == specs.INVALID then wrong(t("build.fetch: extract is true, or { strip = n }")) end
    local want = spec.sha256:lower()
    -- The file of a file URL is an input even when the cache has its bytes:
    -- a change there is a change of what the script was given (and it is a
    -- read, like any other).
    if spec.url:match("^file://") then
      local path = spec.url:sub(8)
      local real = host.canonical(path)
      local allowed, message = host.read_check(real, "build.fetch()", path)
      if not allowed then return nil, message, "permission" end
      host.record("file", real)
    end
    local dir = ("%s/fetch/%s"):format(request.cache, want)
    local data = dir .. "/data"
    local bytes = fs.is_file(data) and fs.read(data)
    if bytes and internal.sha256(bytes) ~= want then
      fs.remove(data)
      bytes = nil
    end
    if not bytes then
      local err, code
      bytes, err, code = download(spec.url)
      if not bytes then return nil, err, code end
      local got = internal.sha256(bytes)
      if got ~= want then
        coded("E1109",
          t("the file at {url} has the hash {got}, not {want} (E1109)", { url = spec.url, got = got, want = want }))
      end
      assert(fs.mkdir(dir, { parents = true }))
      local temporary = ("%s.%d.tmp"):format(data, internal.pid())
      assert(fs.write(temporary, bytes))
      assert(fs.rename(temporary, data))
    end
    host.fetched[want] = true
    if not spec.extract then return data end
    local strip = type(spec.extract) == "table" and spec.extract.strip or 0
    if type(strip) ~= "number" or strip < 0 or strip ~= math.floor(strip) then
      wrong(t("build.fetch: extract is true, or { strip = n }"))
    end
    local into = ("%s/x%d"):format(dir, strip)
    if not fs.is_dir(into) then
      local temporary = ("%s.%d.tmp"):format(into, internal.pid())
      fs.remove(temporary, { recursive = true })
      local report, err, code = require("@std.archive").extract(data, temporary, { strip = strip })
      if not report then return nil, err, code end
      replace_dir(temporary, into)
    end
    return into
  end

  ---Copies a file the script made, or a file of the project, to the command's output.
  ---@param path string
  ---@param dest string
  function api.install(path, dest)
    local ok, problem = require("luna.cmd.build.child").valid_path(dest)
    if not ok then wrong(problem) end
    local shown = require("luna.cmd.build.permissions").show
    local real = type(path) == "string" and fs.realpath(path)
    real = real and permissions.to_slash(real)
    if real and (compile.built(path) or (inside(real, host.canonical(work)) and fs.is_file(real))) then
      host.installs[#host.installs + 1] = { source = real, dest = dest }
      return
    end
    -- A file of the project: a read like any other (the sandbox's rules,
    -- links resolved), and an input of the script.
    if type(path) == "string" and require("luna.cmd.build.child").valid_path(path) then
      local absolute = root .. "/" .. path
      local canonical = host.canonical(absolute)
      local allowed, message = host.read_check(canonical, "build.install()", absolute)
      if not allowed then coded("E1102", message) end
      if fs.is_file(canonical) then
        host.record("file", canonical)
        host.installs[#host.installs + 1] = { source = canonical, dest = dest }
        return
      end
    end
    wrong(t("build.install takes a file of the project, or one the script built or wrote in build.out: {path}",
      { path = shown(path) }))
  end

  return api
end

return tools
