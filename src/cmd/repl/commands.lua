-- The REPL's commands (internals/specs/luna-repl.md): `:help`, `:doc`, `:load`, `:reload`, `:reset`, `:clear`
-- and `:quit`, on the terminal and on a pipe. A command is recognised only at the start of an entry, alone on
-- its line. Luna's own code: nothing here runs inside the box except through the agent.
local color = require("@std.color")
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local commands = {}

-- The help (`:help`): two sections, each a bold heading and one item per line, the key (or command) in the accent
-- colour of the banner, padded to the widest key of its section, a gap, then the description (plain). A description
-- too wide for the terminal wraps under itself.
local INDENT, GAP = "  ", 2
local HEADING_STYLE = { bold = true }
local KEY_STYLE = { fg = "blue", bold = true } -- the banner's accent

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

-- The words of `text` in lines of at most `width` columns (a line of one word stays whole).
local function wrap(text, width)
  if not width or width < 20 or (tty.width(text) or #text) <= width then return { text } end
  local lines, line = {}, nil
  for word in text:gmatch("%S+") do
    if line and (tty.width(line .. " " .. word) or 0) > width then
      lines[#lines + 1] = line
      line = word
    else
      line = line and (line .. " " .. word) or word
    end
  end
  lines[#lines + 1] = line
  return lines
end

-- A section: its heading, then `rows` of {key, description}.
local function section(ctx, heading, rows)
  local out = ctx.out
  local depth = tty.colors(out)
  local function paint(text, style)
    if depth > 0 then return color.paint(text, style, depth) end
    return text
  end
  local widest = 0
  for _, row in ipairs(rows) do widest = math.max(widest, tty.width(row[1]) or #row[1]) end
  local room = ctx.terminal and ((tty.size(out)) or 80) - (#INDENT + widest + GAP) or nil
  out:write(paint(heading, HEADING_STYLE), "\n")
  for _, row in ipairs(rows) do
    local key, lines = row[1], wrap(row[2], room)
    local pad = (" "):rep(widest - (tty.width(key) or #key) + GAP)
    out:write(INDENT, paint(key, KEY_STYLE), pad, lines[1], "\n")
    for i = 2, #lines do out:write((" "):rep(#INDENT + widest + GAP), lines[i], "\n") end
  end
end

local function help(ctx)
  local sections = {}
  if ctx.terminal then
    sections[#sections + 1] = { t("Keys"), {
      { "← → Ctrl-A Ctrl-E", t("move along the line") },
      { "Alt-B Alt-F", t("move by word") },
      { "Ctrl-W Ctrl-U Ctrl-K", t("cut a word, to the start, to the end") },
      { "Ctrl-Y", t("paste what was cut") },
      { "Alt-Enter", t("add a line") },
      { "Tab", t("complete") },
      { "↑ ↓", t("history that starts with what is typed") },
      { "Ctrl-R", t("search the history") },
      { "Ctrl-L", t("clear the screen") },
      { "Ctrl-C", t("clear the input, stop what runs, or quit on an empty line") },
      { "Ctrl-D", t("quit on an empty line") },
    } }
  end
  sections[#sections + 1] = { t("Commands"), {
    { ":help", t("this help") },
    { ":doc <name>", t("the documentation of a name") },
    { ":load <file>", t("run a file in the session") },
    { ":reload [module]", t("forget a module, or every project module") },
    { ":reset", t("a new session") },
    { ":clear", t("clear the screen") },
    { ":quit", t("quit") },
  } }
  for i, block in ipairs(sections) do
    if i > 1 then ctx.out:write("\n") end
    section(ctx, block[1], block[2])
  end
  ctx.out:flush()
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
