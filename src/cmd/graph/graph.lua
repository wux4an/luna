-- `luna graph` (internals/specs/luna-graph.md): how a program's pieces fit, from the scan `luna build` does
-- on bytecode. The flags become the pipeline: resolve -> model -> (sizes) -> view -> one of the formats.
local cli = require("@std.cli")
local fs = require("@std.fs")
local tty = require("@std.tty")
local dot = require("luna.cmd.graph.dot")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local tree = require("luna.cmd.graph.tree")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local function fail(message, code)
  ui.fail("graph", message, code)
end

local function width_of()
  local columns = tty.size(io.stdout)
  if columns then return columns end
  return tonumber(os.getenv("COLUMNS") or "") or 80
end

-- The packages tree (`--deps`): lines. A package already shown is `↑`, one that leads back to a package above
-- it `↺`, one the lock does not have `not in Luna.lock`.
local function package_lines(project, lock)
  local direct = {}
  for name in pairs(project.dependencies or {}) do direct[#direct + 1] = name end
  table.sort(direct)
  local view = model.packages(lock, direct)
  local lines = { project.package.name }
  local shown, stack = {}, {}
  local function walk(name, prefix, last)
    local package = view.packages[name]
    local text = ("%s%s%s"):format(prefix, last and "└── " or "├── ", model.show(name))
    if not package then
      lines[#lines + 1] = text .. " (" .. t("not in Luna.lock") .. ")"
      return
    end
    text = text .. " " .. package.version
    if stack[name] then
      lines[#lines + 1] = text .. " ↺"
      return
    end
    if shown[name] then
      lines[#lines + 1] = text .. " ↑"
      return
    end
    shown[name] = true
    if #package.modules > 0 then
      local modules = {}
      for i, module in ipairs(package.modules) do modules[i] = model.show(module) end
      text = text .. "  " .. t("modules") .. ": " .. table.concat(modules, ", ")
    end
    lines[#lines + 1] = text
    local below = prefix .. (last and "    " or "│   ")
    stack[name] = true
    for i, child in ipairs(package.requires) do walk(child, below, i == #package.requires) end
    stack[name] = nil
  end
  for i, name in ipairs(direct) do walk(name, "", i == #direct) end
  if #direct == 0 then lines[#lines + 1] = t("no dependencies") end
  return lines, view, direct
end

local function package_json(project, view, direct)
  local function enc(value)
    local json = require("@std.json")
    return json.encode(type(value) == "string" and model.exact(value) or value)
  end
  local items = {}
  local names = {}
  for name in pairs(view.packages) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local package = view.packages[name]
    local requires, modules = {}, {}
    for i, n in ipairs(package.requires) do requires[i] = enc(n) end
    for i, n in ipairs(package.modules) do modules[i] = enc(n) end
    items[#items + 1] = ('    {"name":%s,"version":%s,"modules":[%s],"requires":[%s]}'):format(enc(name),
      enc(package.version), table.concat(modules, ","), table.concat(requires, ","))
  end
  local roots, unlocked = {}, {}
  for i, n in ipairs(direct) do
    roots[i] = enc(n)
    if not view.packages[n] then unlocked[#unlocked + 1] = enc(n) end
  end
  return ('{\n  "version": 1,\n  "project": %s,\n  "roots": [%s],\n  "unlocked": [%s],\n  "packages": %s\n}\n'):format(
    enc(project.package.name), table.concat(roots, ","), table.concat(unlocked, ","),
    #items == 0 and "[]" or "[\n" .. table.concat(items, ",\n") .. "\n  ]")
end

local function package_dot(project, view, direct)
  local quote = dot.quote
  local out = { "digraph luna {", "  rankdir=TB;", "  node [shape=box];" }
  local from = quote(model.show(project.package.name))
  for _, name in ipairs(direct) do out[#out + 1] = ("  %s -> %s;"):format(from, quote(model.show(name))) end
  local names = {}
  for name in pairs(view.packages) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    for _, child in ipairs(view.packages[name].requires) do
      out[#out + 1] = ("  %s -> %s;"):format(quote(model.show(name)), quote(model.show(child)))
    end
  end
  out[#out + 1] = "}"
  return table.concat(out, "\n") .. "\n"
end

-- The files of the program: its entry and every module found on disk, as real paths. `-o` never writes one.
local function sources_of(program)
  local set = {}
  local function add(path)
    local real = path and fs.realpath(path)
    if real then set[real] = true end
  end
  add(program.entry.path)
  for _, module in ipairs(program.modules) do
    if module.path and module.name:sub(1, 5) ~= "@std." then add(module.path) end
  end
  return set
end

local function output(text, path, protected)
  if not path then
    io.stdout:write(text)
    return
  end
  local real = fs.realpath(path)
  if real and protected and protected[real] then
    fail(t("{path} is a module of the program: -o would overwrite your source", { path = path }), "E1505")
  end
  local ok, err = fs.write(path, text, { atomic = true })
  if not ok then fail(t("write failed: {error}", { error = err }) .. " (" .. path .. ")", "E1505") end
end

-- The graph of a program: resolve, model, sizes, then the view the flags ask for. Nothing is fetched: the
-- project's dependencies are what `.luna/deps` holds, and those of Luna.lock that it does not are nodes
-- marked `not fetched`. build.lua runs, as `luna build` runs it (the modules it generates are part of the
-- program); it is the only thing that may write under `.luna/`.
local function build_graph(flags, entry, project)
  local targets = require("luna.cmd.build.targets")
  local target, terr, tcode = targets.resolve(flags.target, internal.host_triple())
  if not target then fail(terr, tcode) end
  local mode = flags.optimize or (project and project.build.optimize) or "speed"
  local root = project and project.root
  if not root then
    local absolute = fs.realpath(entry:match("^(.*)/[^/]*$") or ".")
    root = absolute and internal.find_root(absolute)
  end
  local lock, absent
  if root then
    local read, lerr, lcode = require("luna.cmd.deps.lock").read(root)
    if not read then fail(lerr, lcode) end
    lock = read
    if read.exists and not internal.mirror_valid(root) then absent = model.lock_modules(read) end
  end
  local generated, natives = {}, {}
  if project and require("luna.cmd.build.script").path(project) then
    local script = require("luna.cmd.build.script").run(project, { target = target, mode = mode })
    for _, module in ipairs(script and script.modules or {}) do generated[module.name] = module.file end
    for _, native in ipairs(script and script.natives or {}) do natives[native.name] = native end
  end
  local program, err, code = require("luna.cmd.build.resolve").program(entry, generated, natives, { absent = absent })
  if not program then fail(err, code) end
  local graph = model.build(program, { lock = lock })
  if flags.sizes or flags.format == "treemap" then
    local runtime = require("luna.cmd.build.runtime")
    local own, runtime_size, scode
    own, runtime_size, scode = sizes.measure(program, graph, function(kind, name)
      if kind == "runtime" then return runtime.object(target, mode, {}) end
      return runtime.std_object(name, target, mode, {})
    end)
    if not own then fail(runtime_size, scode) end
    sizes.apply(graph, own, runtime_size)
  end
  if not flags.std then graph = model.collapse(graph) end
  -- --focus first, then --depth counts from the focused module
  if flags.focus then
    local id = model.find(graph, flags.focus)
    if not id then
      fail(t("{name} is not in the graph of this program (@std's parts are shown with --std)",
        { name = model.show(flags.focus) }), "E1503")
    end
    graph = model.focus(graph, id)
  end
  if flags.depth then graph = model.depth(graph, flags.depth) end
  return graph, program
end

local FORMATS = { "tree", "grouped", "dot", "json", "svg", "treemap" }

local function run(ctx)
  local flags = ctx.flags
  flags.format = flags.format or "tree"
  local image = flags.format == "svg" or flags.format == "treemap"
  if (flags.layout or flags.style) and flags.format ~= "svg" then
    ctx:usage_error({ kind = "conflict" }, t("--layout and --style are for --format svg"))
  end
  if (flags.target or flags.optimize) and not (flags.sizes or flags.format == "treemap") then
    ctx:usage_error({ kind = "conflict" }, t("-t and -O are for --sizes (and --format treemap)"))
  end
  if flags.deps and (flags.sizes or flags.focus or flags.std or flags.depth or ctx.args.entry) then
    ctx:usage_error({ kind = "conflict" },
      t("--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"))
  end
  if flags.deps and (image or flags.format == "grouped") then
    ctx:usage_error({ kind = "conflict" }, t("--deps is shown as tree, dot or json"))
  end
  if image and not flags.output and tty.is_terminal(io.stdout) then
    fail(t("--format {format} writes an image: use -o <file> or redirect the output", { format = flags.format }),
      "E1502")
  end

  local root = config.find(".")
  local project
  if root then
    local loaded, err, code = config.load(root)
    if not loaded then fail(err, code) end
    project = loaded
  end

  if flags.deps then
    if not project then
      fail(t("--deps needs a project: there is no Luna.toml in this directory or above"), "E1504")
    end
    local lock, err, code = require("luna.cmd.deps.lock").read(project.root)
    if not lock then fail(err, code) end
    if next(project.dependencies or {}) and not lock.exists then
      fail(t("Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"), "E1506")
    end
    local lines, view, direct = package_lines(project, lock)
    local protected = {}
    for _, name in ipairs({ "Luna.toml", "Luna.lock" }) do
      local real = fs.realpath(project.root .. "/" .. name)
      if real then protected[real] = true end
    end
    if flags.format == "json" then
      output(package_json(project, view, direct), flags.output, protected)
    elseif flags.format == "dot" then
      output(package_dot(project, view, direct), flags.output, protected)
    else
      output(table.concat(lines, "\n") .. "\n", flags.output, protected)
    end
    return 0
  end

  local entry = ctx.args.entry
  if not entry then
    if not project then
      fail(t("no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) "
        .. "or create a project (luna init)"), "E0607")
    end
    if not project.build.entry then
      fail(t("this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"), "E1501")
    end
    entry = require("luna.cmd.lib.paths").from_cwd(project.root .. "/" .. project.build.entry)
  else
    project = nil -- a file is not the project's build: no build script, no [build]
  end
  local graph, program = build_graph(flags, entry, project)
  local protected = sources_of(program)

  local text
  local format = flags.format
  local depth = (flags.output == nil) and tty.colors(io.stdout) or 0
  local view = { depth = depth, width = width_of(), sizes = flags.sizes }
  if format == "tree" then
    text = table.concat(tree.lines(graph, view), "\n") .. "\n"
  elseif format == "grouped" then
    text = table.concat(tree.grouped(graph, view), "\n") .. "\n"
  elseif format == "dot" then
    text = dot.encode(graph)
  elseif format == "json" then
    text = dot.json(graph)
  elseif format == "svg" then
    text = require("luna.cmd.graph.svg").render(graph, { layout = flags.layout or "down", style = flags.style or "box" })
  else
    text = require("luna.cmd.graph.treemap").render(graph)
  end
  output(text, flags.output, protected)
  return 0
end

return cli.command("graph [entry]", t("Show how a program's modules fit: a tree, an image, DOT or JSON"), {
    format = cli.choice("--format", t("tree (default), grouped, dot, json, svg or treemap (what each module adds)"),
      FORMATS),
    layout = cli.choice("--layout", t("for svg: down (default), right or radial"), { "down", "right", "radial" }),
    style = cli.choice("--style", t("for svg: box (default) or dot"), { "box", "dot" }),
    output = cli.path("-o, --output", t("write there (default: standard output)")),
    std = cli.flag("--std", t("expand @std: its modules, internal parts and native cores")),
    deps = cli.flag("--deps", t("the packages of Luna.lock, not the modules")),
    sizes = cli.flag("--sizes", t("what each module adds to a binary, and what removing it saves")),
    target = cli.string("-t, --target", t("for --sizes: os/arch (default: the host)"), { placeholder = "target" }),
    optimize = cli.choice("-O, --optimize", t("for --sizes: what to optimize for (default: speed)"),
      { "speed", "size", "debug" }),
    focus = cli.string("--focus", t("only what a module depends on and what uses it"), { placeholder = "module" }),
    depth = cli.int("--depth", t("cut the tree at N levels"), { min = 1 }),
  }, run):arg("entry", t("the program's entry (default: the project's)"))
  :example("luna graph", t("the project's modules as a tree"))
  :example("luna graph --sizes --std", t("what each module, @std's too, adds to a binary"))
  :example("luna graph --format svg -o modules.svg", t("a picture of the modules"))
  :epilog(t("The graph comes from the literal requires luna build finds on bytecode; nothing is run."))
