-- binaries.sh: skip-on macos,windows (it starts luna workers, which get the listening socket as an inherited descriptor: macOS runs it on the real luna in quick-macos, and Windows cannot pass a descriptor to a program)
-- @std.http.server's workers (internals/specs/std-http.md, "Workers and
-- reloads"): a program with `workers = 2` run as a child; its workers share
-- the supervisor's socket, a dead one is started again, a reload swaps
-- them, TERM stops everything.
local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local client = require("@std.http.client")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local SCRIPT = [[
local env = require("@std.env")
local server = require("@std.http.server")
local app = server.app()
app:get("/", function(c) return c:text(tostring(env.pid())) end)
app:get("/crash", function() os.exit(3) end)
local function say(...) io.stdout:write(table.concat({...}, " ") .. "\n") io.stdout:flush() end
app:on("listen", function(info)
    if not os.getenv("LUNA_HTTP_WORKER") then say("port", info.addresses[1].port, env.pid()) end
end)
app:on("worker", function(w) say("worker", w.id) end)
assert(app:listen("127.0.0.1:0", {workers = 2, shutdown_timeout = 2}))
if not os.getenv("LUNA_HTTP_WORKER") then say("stopped") end
]]

test("workers share the socket, come back when they die, reload, and stop", function()
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/app.lua", SCRIPT))
  local child = assert(process.spawn({ LUNA, "run", dir .. "/app.lua" }, { stdout = "pipe", group = true }))
  local lines = child:lines()
  -- The next line that starts with `prefix`, within a deadline.
  local function expect(prefix)
    while true do
      local line, _, code = async.timeout(20, lines)
      if code == "timeout" or line == nil then
        child:kill("KILL")
        error("no line starting with " .. prefix, 2)
      end
      if line:sub(1, #prefix) == prefix then return line end
    end
  end
  local port, supervisor = expect("port"):match("^port (%d+) (%d+)$")
  expect("worker")
  expect("worker")
  local base = ("http://127.0.0.1:%s"):format(port)
  local close = { headers = { Connection = "close" } }
  local pids = {}
  for _ = 1, 20 do
    local res = assert(client.fetch(base .. "/", close))
    pids[res:body()] = true
  end
  test.eq(pids[supervisor], nil)
  assert(next(pids), "a worker answered")
  -- A worker that dies is started again; the socket keeps serving.
  local _, _, code = client.fetch(base .. "/crash", close)
  test.eq(code, "closed")
  expect("worker")
  assert(client.fetch(base .. "/", close))
  -- A reload: two new workers.
  assert(process.kill(tonumber(supervisor), "HUP"))
  expect("worker")
  expect("worker")
  assert(client.fetch(base .. "/", close))
  -- TERM stops the workers and the supervisor.
  assert(process.kill(tonumber(supervisor), "TERM"))
  expect("stopped")
  test.eq(assert(child:wait(20)).code, 0)
  test.eq(select(3, client.fetch(base .. "/", close)), "refused")
  fs.remove(dir, { recursive = true })
end)
