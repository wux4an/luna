-- binaries.sh: skip (@std.bridge.main starts a host: tests/bridge/ runs one end to end)
-- @std.bridge: the luna side of a bridge client. A host runs the code in a box and fills in `server.current`;
-- here a stand-in plays it (tests/bridge/ has the real thing).
local bridge = require("@std.bridge")
local test = require("@std.test")

local KEY = "@std.bridge.internal.server"

local function with_client(fn)
  local saved = package.loaded[KEY]
  local calls = {}
  package.loaded[KEY] = {
    current = {
      id = "abc",
      engine = "Lua_5.1",
      call = function(target, ...)
        calls[#calls + 1] = { target.name, ... }
        return "answer", ...
      end,
    },
  }
  local ok, err = pcall(fn, calls)
  package.loaded[KEY] = saved
  if not ok then error(err, 0) end
end

test("outside a bridge there is no engine", function()
  test.raises(function() return bridge.engine.x() end, "not in a bridge")
  test.raises(function() return bridge.engine.game.window.size() end, "not in a bridge")
  test.raises(function() return bridge.client() end, "not in a bridge")
end)

test("a call of the engine names the function by its dotted path", function()
  with_client(function(calls)
    test.eq({ bridge.engine.player_pos(7) }, { "answer", 7 })
    test.eq({ bridge.engine.game.window.size("a", "b") }, { "answer", "a", "b" })
    test.eq(calls, { { "player_pos", 7 }, { "game.window.size", "a", "b" } })
  end)
end)

test("the client is its id and its engine's Lua", function()
  with_client(function()
    test.eq(bridge.client(), { id = "abc", engine = "Lua_5.1" })
  end)
end)

test("main refuses a command line that is not serve", function()
  local stderr = io.stderr
  local written = {}
  io.stderr = { write = function(_, ...) written[#written + 1] = table.concat({ ... }) end }
  local ok, code = pcall(bridge.main, { "nonsense" })
  io.stderr = stderr
  test.ok(ok)
  test.eq(code, 2)
  test.ok(written[1]:find("usage", 1, true))
end)
