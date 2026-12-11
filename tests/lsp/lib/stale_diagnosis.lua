-- Run inside LuaLS (`luals.run_script(this, {<install>, <work dir>, "fix"|"nofix"})`): LuaLS's own diagnostics
-- provider, driven here with its timers held where the race needs them, goes through the sequence that left a change
-- without diagnostics on the macOS runners (internals/specs/luals.md, decision 18):
--
--   v1 has a syntax error and is diagnosed (opened while the workspace loads, as editors do), and everything it
--   started ends; v2 has no problem: its diagnosis publishes an empty list at once (through `clear`) and goes on with
--   its checks; v2's `unused-local` check runs; v3 (an unused local) arrives; v2's other checks end before v3's
--   diagnosis may start (it waits 0.1 s, then a turn of LuaLS's queue); then time goes on.
--
-- It writes `diagnosed` when v3's `unused-local` was published and v2's diagnosis stopped at v3 (cancelled), with
-- `, the older diagnosis went on` when v2's ran checks after v3, `lost` when v3 was never diagnosed,
-- `missed` when the sequence could not be made (v2's diagnosis had ended before v3); an error exits with 1. With `fix`
-- it applies luna's src/luals/fixes.lua first, as luna's plugin does. Every check but `unused-local` costs a
-- millisecond more, so that `unused-local` comes early in v2's order (LuaLS sorts its checks by their measured cost);
-- the sequence needs it only before the last, and says `missed` otherwise.
--
-- With a fourth argument `open`, it opens a clean document whose text differs from the file instead and writes how
-- many diagnoses of it ran: the fix must not change that number (the opening's `clear` still closes what was waiting).
---@diagnostic disable: lowercase-global
local home, dir, mode, scenario = arg[1], arg[2], arg[3], arg[4]
package.path = home .. "/script/?.lua;" .. home .. "/script/?/init.lua;" .. package.path

local fs = require("bee.filesystem")
local util = require("utility")
ROOT = fs.path(home)
LOGPATH = dir .. "/log"
METAPATH = dir .. "/meta"
util.enableCloseFunction()
util.enableFormatString()
log = require("log")
log.init(ROOT, fs.path(LOGPATH) / "service.log")
require("tracy")
require("cli")

local await = require("await")
local timer = require("timer")
local furi = require("file-uri")
local define = require("proto.define")
local proto = require("proto")
local client = require("lclient")()
client:_fakeProto()
client:_flushServer()
client:_localLoadFile()

local failed
local function fail(message)
  io.stderr:write(message, "\n")
  failed = failed or message
end
await.setErrorHandle(function(...) fail(log.error(...)) end)
if mode == "fix" and not dofile(home .. "/luna/fixes.lua").stale_diagnosis() then
  fail("fixes.lua found nothing to fix")
end

-- Every check, wrapped: the others cost a millisecond more, `unused-local` says which diagnosis ran it.
local unused_by, v2, went_on
local clock = os.clock
for name in pairs(define.DiagnosticDefaultSeverity) do
  local module = "core.diagnostics." .. name
  local ok, check = pcall(require, module)
  if ok and type(check) == "function" then
    package.loaded[module] = function(...)
      -- (v2's diagnosis checking after v3 arrived: it was not cancelled)
      if v2 and coroutine.running() == v2 then went_on = true end
      if name == "unused-local" then
        unused_by = coroutine.running()
      else
        local start = clock()
        repeat until clock() - start > 0.001
      end
      return check(...)
    end
  end
end

-- What LuaLS sent (proto.send is the client's fake): the publishes of the document.
local uri = furi.encode(dir .. "/src/main.lua")
local published = {}
client.onSend = function(_, data)
  if data.method == "textDocument/publishDiagnostics" and data.params.uri == uri then
    local codes = {}
    for _, d in ipairs(data.params.diagnostics) do codes[#codes + 1] = tostring(d.code) end
    published[#published + 1] = codes
  end
end

-- One turn of LuaLS's loop; `held`: no timer fires.
local function turn(held)
  if not held then timer.update() end
  local worked = await.step()
  if not worked and not held then timer.timeJump(0.05) end
  return worked
end

-- Ten seconds of LuaLS's time, everything pending run to its end.
local function settle()
  for _ = 1, 200 do
    timer.timeJump(0.05)
    timer.update()
    while await.step() do end
  end
end

local function until_published(match, what)
  for _ = 1, 20000 do
    if published[#published] and match(published[#published]) then return true end
    turn(false)
  end
  fail("no publish of " .. what)
end

local function has(code)
  return function(codes)
    for _, c in ipairs(codes) do
      if c == code then return true end
    end
    return false
  end
end

local function send(method, params) proto.doMethod({ method = method, params = params }) end

local function result()
  -- As in an editor's session: the document is opened before the workspace is loaded, so v1's diagnostics come from
  -- the workspace's diagnosis, which v2's change then stops.
  proto.doMethod({ id = 1, method = "initialize", params = { rootUri = furi.encode(dir), capabilities = {} } })
  send("initialized", {})
  send("textDocument/didOpen", { textDocument = { uri = uri, languageId = "lua", version = 1, text = "local = 1\n" } })
  if not until_published(has("miss-name"), "v1's syntax error") then return end
  settle()

  send("textDocument/didChange", {
    textDocument = { uri = uri, version = 2 },
    contentChanges = { { text = "local fixed = 1\nprint(fixed)\n" } },
  })
  if not until_published(function(codes) return #codes == 0 end, "v2's empty list") then return end
  unused_by = nil
  for _ = 1, 1000 do
    if unused_by then break end
    turn(true)
  end
  if not unused_by or coroutine.status(unused_by) == "dead" then return "missed" end

  send("textDocument/didChange", {
    textDocument = { uri = uri, version = 3 },
    contentChanges = { { text = "local again = 1\n" } },
  })
  -- (LuaLS applies a message on a timer of 1 ms: 2 ms pass, which v3's diagnosis, 0.1 s away, does not see)
  timer.timeJump(0.002)
  timer.update()
  v2 = unused_by
  while turn(true) do end -- v2's other checks, before v3's diagnosis may start

  for _ = 1, 400 do -- 20 s of LuaLS's time
    turn(false)
    if has("unused-local")(published[#published] or {}) then
      return went_on and "diagnosed, the older diagnosis went on" or "diagnosed"
    end
  end
  return "lost"
end

-- The `open` scenario: how many diagnoses of the document ran.
local function opened()
  local diagnostic = require("provider.diagnostic")
  local diagnose, count = diagnostic.doDiagnostic, 0
  diagnostic.doDiagnostic = function(u, ...)
    if u == uri then count = count + 1 end
    return diagnose(u, ...)
  end
  proto.doMethod({ id = 1, method = "initialize", params = { rootUri = furi.encode(dir), capabilities = {} } })
  send("initialized", {})
  settle()
  send("textDocument/didOpen", {
    textDocument = {
      uri = uri,
      languageId = "lua",
      version = 1,
      text = "local fixed = 1\nprint(fixed)\n",
    },
  })
  settle()
  return tostring(count)
end

local said = scenario == "open" and opened() or result()
if failed then os.exit(1, true) end
io.write(tostring(said), "\n")
os.exit(0, true)
