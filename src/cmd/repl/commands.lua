-- The REPL's commands (internals/specs/luna-repl.md): `:help`, `:doc`, `:load`, `:reload`, `:reset`, `:clear`
-- and `:quit`, on the terminal and on a pipe. A command is recognised only at the start of an entry, alone on
-- its line. Luna's own code: nothing here runs inside the box except through the agent.
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local commands = {}

local USAGE = {
  doc = ":doc <name>",
  load = ":load <file>",
}

---Splits an entry into a command and its argument; nil when it is not one of the commands.
---@param text string
---@return string? name
---@return string? argument
function commands.parse(text)
  if text:find("\n", 1, true) then return nil end
  local name, argument = text:match("^:(%a+)%s*(.-)%s*$")
  if not name then return nil end
  if not commands.known[name] then return nil end
  return name, argument
end

local function say(out, text)
  out:write(text, "\n")
  out:flush()
end

local function help(ctx)
  if ctx.terminal then
    say(ctx.out, t("keys: arrows, Ctrl-A/E and Alt-B/F move; Ctrl-W/U/K cut, Ctrl-Y pastes\n"
      .. "      Alt-Enter adds a line; Ctrl-L clears the screen; Tab completes\n"
      .. "      Up/Down walk the history by what is typed; Ctrl-R searches it\n"
      .. "      Ctrl-C clears the input or stops what runs; Ctrl-D on an empty input quits"))
  end
  say(ctx.out, t("commands: :help  :doc <name>  :load <file>  :reload [module]\n          :reset  :clear  :quit"))
  return "ok"
end

local function doc(ctx, name)
  local session = ctx.session
  if name == "" then
    ui.error(t("{usage} needs an argument", { usage = USAGE.doc }), "E1303")
    return "error"
  end
  -- A session's own name (`fs.read` with `fs` a local) is the documented one it stands for.
  local path = {}
  for word in name:gmatch("[^.:]+") do path[#path + 1] = word end
  if #path > 0 and not name:find("^@?std[%.]") then
    local key = session.api.qualify(path)
    if key then name = key end
  end
  local model = require("luna.cmd.doc.model")
  local terminal = require("luna.cmd.doc.terminal")
  local info = session.info
  local sources = terminal.sources(name, {
    project = function()
      local m, message, code = model.build({ project = info and info.project, dir = ".", language = t.language })
      return m, message, code
    end,
    std = model.std,
    std_only = not (info and info.root),
    std_modules = model.std_modules(),
  })
  ctx.out:flush()
  local ok, message, code = terminal.show(name, { sources = sources, out = ctx.out })
  ctx.out:flush()
  if not ok then
    ui.error(message, code)
    return "error"
  end
  return "ok"
end

local function load_file(ctx, file)
  if file == "" then
    ui.error(t("{usage} needs an argument", { usage = USAGE.load }), "E1303")
    return "error"
  end
  return ctx.session:load(file)
end

local function reload(ctx, name)
  local done, missing = ctx.session:reload(name ~= "" and name or nil)
  if missing then
    say(ctx.out, t("{name} is not loaded", { name = name }))
  elseif #done == 0 then
    say(ctx.out, t("no module is loaded from the project"))
  else
    say(ctx.out, t("reloaded: {names}", { names = table.concat(done, ", ") }))
  end
  return "ok"
end

local function reset(ctx)
  local ok, message = ctx.session:reset()
  if not ok then
    ui.error(message, "E0001")
    return "error"
  end
  return "ok"
end

local function clear(ctx)
  if ctx.terminal then ctx.out:write("\27[H\27[2J") end
  return "ok"
end

local HANDLERS = {
  help = help,
  doc = doc,
  load = load_file,
  reload = reload,
  reset = reset,
  clear = clear,
  quit = function() return "quit" end,
}

commands.known = {}
for name in pairs(HANDLERS) do commands.known[name] = true end

---Runs a command. `ctx` is `{session, out, terminal}`. Returns `"quit"` (end the REPL), or the status of the
---command: `"ok"` or `"error"`.
---@param ctx table
---@param name string
---@param argument string
---@return string status
function commands.run(ctx, name, argument)
  return HANDLERS[name](ctx, argument)
end

return commands
