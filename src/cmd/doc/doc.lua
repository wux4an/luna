-- `luna doc` (docs/specs/luna-doc.md): the documentation of a project, from
-- its annotated Lua. `luna doc <name>` answers in the terminal (a module,
-- a function, a type, a method; the project's, then @std's).
local cli = require("@std.cli")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

-- The project's model (nil when the directory has no Lua to document).
local function project_model(project, private)
  local model = require("luna.cmd.doc.model")
  local m, err, code = model.build({ project = project, dir = ".", language = t.language })
  if not m then ui.fail("doc", err, code) end
  m.private = private
  return m
end

-- --format md|json: the files, to `-o` (a directory; `-` is stdout).
local function write_format(m, options, project, title)
  local export = require("luna.cmd.doc.export")
  local files
  if options.format == "json" then
    files = { ["luna-doc.json"] = export.json(m) }
  else
    files = export.markdown(m, title)
  end
  local names = {}
  for name in pairs(files) do names[#names + 1] = name end
  table.sort(names, function(a, b)
    if (a == "index.md") ~= (b == "index.md") then return a == "index.md" end
    return a < b
  end)
  if options.output == "-" then
    for _, name in ipairs(names) do io.stdout:write(files[name], options.format == "md" and "\n" or "") end
    io.stdout:flush()
    return
  end
  local fs = require("@std.fs")
  local dir = options.output or ((project and project.root .. "/" .. project.doc.output) or "dist/doc")
  for _, name in ipairs(names) do
    local ok, err = fs.write(dir .. "/" .. name, files[name], { parents = true, atomic = true })
    if not ok then ui.fail("doc", err, "E0001") end
  end
  io.stdout:write(t("luna doc: {count} file(s) in {dir}", {
    count = #names, dir = require("luna.cmd.lib.paths").from_cwd(fs.absolute(dir) or dir) }), "\n")
  io.stdout:flush()
end

local function doc(options)
  local project
  local root = config.find(".")
  if root then
    local err, code
    project, err, code = config.load(root)
    if not project then ui.fail("doc", err, code) end
  end
  local private = options.private or (project and project.doc.private) or false
  local model = require("luna.cmd.doc.model")
  local name = options.name
  local std_only = name and (name == "@std" or name:match("^@std%."))
  local models = {}
  if not std_only then models[#models + 1] = project_model(project, private) end
  local std, std_err, std_code = model.std()
  if not std then ui.fail("doc", std_err, std_code) end
  models[#models + 1] = std
  local terminal = require("luna.cmd.doc.terminal")
  if options.format then
    local m = name == "@std" and std or models[1]
    local title = name == "@std" and "@std" or (project and project.package.name) or "."
    return write_format(m, options, project, title)
  end
  if not name or name == "@std" then
    -- An overview, until the site is built here (luna doc's plan, D6).
    local m = name == "@std" and std or models[1]
    local title = name == "@std" and "@std" or (project and project.package.name) or "."
    terminal.overview(m, title, io.stdout)
    io.stdout:flush()
    return
  end
  local ok, err, code = terminal.show(name, { models = models, out = io.stdout })
  io.stdout:flush()
  if not ok then ui.fail("doc", err, code) end
end

return cli.command("doc [name]", t("Document the project from its annotated Lua (or show one name)"), {
    private = cli.flag("--private", t("also what is private (_name, ---@private, ---@package)")),
    format = cli.choice("--format", t("md (one file per module and type) or json (the model)"), { "md", "json" }),
    output = cli.string("-o, --output", t("where --format writes (a directory; - is stdout)"), { placeholder = "dir" }),
  }, function(ctx)
    doc({ name = ctx.args.name, private = ctx.flags.private, format = ctx.flags.format, output = ctx.flags.output })
  end):arg("name", t("a module, function, type or method: greet, greet.hello, User:greeting, fs.read"))
  :example("luna doc greet.hello", t("one function, in the terminal"))
  :example("luna doc fs.read", t("the names of @std too"))
  :example("luna doc --format md", t("Markdown, one file per module, in [doc] output"))
  :epilog(t("Names are the project's first, then @std's. See docs/specs/luna-doc.md."))
