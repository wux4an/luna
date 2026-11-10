-- One luna at a time changes a project's dependencies (internals/specs/dependencies.md, D28, D36): `luna add`,
-- `luna tidy` and the fetch that `run`, `test` and `build` do read Luna.toml, Luna.lock and `.luna/deps/`,
-- decide, and write them back, so two of them at once would lose one's work. The lock is `<root>/.luna/lock`
-- held with flock(2) (`luna.internal.lock_try`): the kernel drops it when its process ends, however it ends, so
-- a project can neither leave a stale lock that blocks luna nor make one look alive. The file is the
-- project's, so it is never trusted (a link, a FIFO or a device is replaced, only 64 bytes are read) and
-- never removed by a holder. It is reentrant inside one process, and waits (30 s) for the owner before E1212.
local fs = require("@std.fs")
local time = require("@std.time")
local t = require("luna.cmd.lib.i18n")

local guard = {}

guard.WAIT = 30

local held = {}

-- Takes the lock, or returns nil, message (and "busy", the owner's pid text, when it stays held).
local function take(path)
  local internal = require("luna.internal")
  local me = tostring(internal.pid())
  local waited = 0
  while true do
    local fd, err = internal.lock_try(path, me .. "\n")
    if type(fd) == "number" then return fd end
    if fd == nil then return nil, err end
    if waited >= guard.WAIT then return nil, "busy", (err:match("^(%d+)")) or "?" end
    time.sleep(0.05)
    waited = waited + 0.05
  end
end

---Runs `fn` while holding the project's dependencies lock.
---@generic T
---@param root string the project's root
---@param fn fun(): T...
---@return T... the results of `fn`, or nil, message, code (E1211, E1212, E0002)
function guard.run(root, fn)
  if held[root] then return fn() end
  local paths = require("luna.cmd.lib.paths")
  local link = paths.link_in(root, ".luna")
  if link then
    return nil, t("the mirror of the dependencies is not written through a link: {path} is one (or not a directory)",
      { path = paths.from_cwd(link) }), "E1211"
  end
  local path = root .. "/.luna/lock"
  local ok, mkdir_err = fs.mkdir(root .. "/.luna", { parents = true })
  if not ok and not fs.is_dir(root .. "/.luna") then return nil, mkdir_err, "E0002" end
  local fd, message, pid = take(path)
  if not fd then
    if message == "busy" then
      return nil, t("another luna (process {pid}) is changing this project's dependencies; waited {seconds} s",
        { pid = tostring(pid), seconds = guard.WAIT }), "E1212"
    end
    return nil, message, "E0002"
  end
  held[root] = true
  local function finish(ok, ...)
    held[root] = nil
    require("luna.internal").lock_release(fd)
    if not ok then error((...), 0) end
    return ...
  end
  return finish(pcall(fn))
end

return guard
