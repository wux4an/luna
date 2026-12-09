-- The stand-in engine of the bridge's tests: a plain Lua 5.1 interpreter compiled from deps/lua-5.1.5 with luna's
-- own compiler, with no luna inside. It runs the SDK as any engine would, so the SDK is tested as a stranger's
-- code. The binary is cached in the test cache (LUNA_CACHE_DIR), made once and renamed into place.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")

local engine = {}

local windows_text = env.os == "windows"

---The variables a program of the system's own is always started with: a Lua built by luna's compiler (plain, with no luna
---runtime) crashes at start on Windows when the environment has no COMSPEC (or PATH), which no real engine ever lacks.
---@return table<string, string>
function engine.system_vars()
  local vars = {}
  if windows_text then
    local root = (os.getenv("SYSTEMROOT") or "C:\\Windows"):gsub("/", "\\")
    -- (the suites start the tests with an empty environment: what a program of the system always has is made from SYSTEMROOT)
    vars.windir = os.getenv("windir") or root
    vars.COMSPEC = os.getenv("COMSPEC") or (root .. "\\System32\\cmd.exe")
    -- (the PATH a Windows program has: the shell of the suites leaves its own `usr` directory, where tasklist is not)
    vars.PATH = root .. "\\System32;" .. root
  end
  return vars
end

engine.LUNA = os.getenv("LUNA") or assert(env.executable())

local compiled

---The path of the stand-in engine (compiled on the first call).
---@return string
function engine.lua()
  if compiled then return compiled end
  local cache = os.getenv("LUNA_CACHE_DIR") or assert(fs.temp_dir())
  local dir = cache .. "/bridge-engine"
  local windows = env.os == "windows"
  local path = dir .. "/lua51s" .. (windows and ".exe" or "")
  if not fs.is_file(path) then
    assert(fs.mkdir(dir, { parents = true }))
    -- (the engine has a `sleep(seconds)` of its own, as a real one does: the SDK is given it with luna.config{sleep})
    local main = assert(fs.read("deps/lua-5.1.5/src/lua.c"))
    local shim = [[
#ifdef _WIN32
#include <windows.h>
#else
#include <time.h>
#endif
static int l_sleep(lua_State *L) {
  double seconds = luaL_checknumber(L, 1);
#ifdef _WIN32
  Sleep((DWORD)(seconds * 1000));
#else
  struct timespec at = {(time_t)seconds, (long)((seconds - (time_t)seconds) * 1e9)};
  nanosleep(&at, NULL);
#endif
  return 0;
}
static int pmain (lua_State *L) {
  lua_pushcfunction(L, l_sleep);
  lua_setglobal(L, "sleep");
  return pmain_(L);
}
]]
    local at = assert(main:find("static int pmain (lua_State *L) {", 1, true))
    main = main:sub(1, at - 1) .. "static int pmain_ (lua_State *L);\n" .. shim ..
      main:sub(at):gsub("static int pmain %(lua_State %*L%) {", "static int pmain_ (lua_State *L) {", 1)
    assert(fs.write(dir .. "/lua_sleep.c", main))
    local sources = { dir .. "/lua_sleep.c" }
    for _, name in ipairs(assert(fs.list("deps/lua-5.1.5/src"))) do
      if name:match("%.c$") and name ~= "luac.c" and name ~= "print.c" and name ~= "lua.c" then
        sources[#sources + 1] = "deps/lua-5.1.5/src/" .. name
      end
    end
    local temp = windows and (dir .. "/lua51-" .. tostring(env.pid()) .. ".exe") or (path .. "." .. tostring(env.pid()))
    local cmd = { engine.LUNA, "cc", "-O1", "-w", "-Ideps/lua-5.1.5/src", "-o", temp }
    if not windows then cmd[#cmd + 1] = "-DLUA_USE_POSIX" end
    for _, source in ipairs(sources) do cmd[#cmd + 1] = source end
    local result = assert(process.run(cmd, { timeout = 240 }))
    assert(result.code == 0, result.stderr)
    -- (another test file may have made it meanwhile, and a running program cannot be replaced on Windows)
    if not fs.rename(temp, path) then
      assert(fs.is_file(path), "the stand-in engine could not be installed")
      fs.remove(temp)
    end
  end
  compiled = path
  return path
end

---Runs `lua <args>` as an engine would, with a small environment. `opts`: `cwd`, `vars`, `timeout` (seconds, 30).
---@param args string[]
---@param opts? table
---@return table result `code`, `stdout`, `stderr`
function engine.run(args, opts)
  opts = opts or {}
  local cmd = { engine.lua() }
  for _, arg in ipairs(args) do cmd[#cmd + 1] = arg end
  local vars = engine.system_vars()
  vars.LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR")
  for key, value in pairs(opts.vars or {}) do vars[key] = value end
  local result = assert(process.run(cmd, { cwd = opts.cwd, env = vars, clear_env = true, timeout = opts.timeout or 30 }))
  if windows_text then
    -- (a Lua built for Windows writes lines with CRLF)
    result.stdout, result.stderr = result.stdout:gsub("\r\n", "\n"), result.stderr:gsub("\r\n", "\n")
  end
  return result
end

return engine
