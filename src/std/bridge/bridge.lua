-- Code that runs in a bridge client's box can reach its engine: LÖVE, Cuberite or any program that embeds Lua
-- and has luna's SDK (`luna bridge`).
--
-- The engine's scripts call luna through the SDK (`luna.std.json.encode(…)`, `luna.call("scores.top")`); the
-- code that runs on the luna side calls back through this module: `bridge.engine.name(…)` calls the function
-- the engine offered with `luna.expose("name", fn)`, and waits for its answer. Outside a bridge host there is
-- no engine: `bridge.engine.x()` raises "not in a bridge".
--
-- # Examples
--
-- ```lua no-run
-- local bridge = require("@std.bridge")
-- local x, y = bridge.engine.player_pos(7)
-- local id = bridge.client().id
-- ```
--
-- # Topics
--
-- ## The engine
-- - [`engine`]
-- - [`client`]
--
-- ## The host
-- - [`main`]

-- Developer notes: the host (src/std/bridge/internal/host.lua) runs each client's box with
-- internal/server.lua, which sets `server.current`; the spec is internals/specs/luna-bridge.md.

---@class std.bridge
local bridge = {}

--- The client that runs the code: which engine instance called, and which Lua it runs.
---@class std.bridge.client
---@field id string the client's id
---@field engine string the engine's Lua, such as `Lua_5.1` or `LuaJIT_2.1.0`

local function current()
  local server = package.loaded["@std.bridge.internal.server"]
  local state = type(server) == "table" and server.current
  if not state then error("not in a bridge: there is no engine to call", 3) end
  return state
end

local Node = {}

-- `engine.game.window.size`: every name below `engine` is a node that calls the function of that dotted name.
local function node(path)
  return setmetatable({ __path = path }, Node)
end

Node.__index = function(self, key)
  return node(rawget(self, "__path") .. "." .. tostring(key))
end

Node.__call = function(self, ...)
  local state = current()
  return state.call({ name = rawget(self, "__path") }, ...)
end

--- The functions the engine offered with `luna.expose`. Calling one waits for its answer; a function that
--- raises in the engine raises here.
---
--- Values cross by copy (tables of data); an engine function passed as an argument is called back.
--- Outside a bridge host it raises "not in a bridge".
---
--- # Examples
---
--- ```lua
--- local ok, message = pcall(function() return bridge.engine.player_pos(7) end)
--- ok --> false
--- message:find("not in a bridge", 1, true) ~= nil --> true
--- ```
---@type table<string, any>
bridge.engine = setmetatable({}, {
  __index = function(_, name) return node(tostring(name)) end,
})

--- The client that runs this code: its id and the engine's Lua.
---
--- # Examples
---
--- ```lua
--- local ok = pcall(bridge.client)
--- ok --> false
--- ```
---
--- # Raises
---
--- Raises "not in a bridge" outside a bridge host.
---@return std.bridge.client client
function bridge.client()
  local state = current()
  return { id = state.id, engine = state.engine }
end

--- The command line of a bundled host (`luna bridge bundle` builds a program that calls it): `serve [--dev]
--- [--detach]` serves the project in the current directory, and returns the exit code.
---
--- # Examples
---
--- ```lua no-run
--- local bridge = require("@std.bridge")
--- os.exit(bridge.main(arg))
--- ```
---@param args string[] the program's `arg`
---@return integer code
function bridge.main(args)
  return require("@std.bridge.internal.host").main(args)
end

return bridge
