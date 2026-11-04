-- `luna doc` (internals/specs/luna-doc.md): the documentation of a project, from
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

-- A path as luna shows it: from the current directory, or absolute when
-- it is not under it.
local function shown(path)
  local fs = require("@std.fs")
  local absolute = fs.absolute(path) or path
  local rel = require("luna.cmd.lib.paths").from_cwd(absolute)
  return rel:match("^%.%./") and absolute or rel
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
    count = #names, dir = shown(dir) }), "\n")
  io.stdout:flush()
end

-- The site: every page and file of luna.cmd.doc.site, written into `dir`;
-- the files a previous build wrote there and this one does not are
-- removed (its list, _luna/manifest.txt), nothing else is touched.
local function write_site(m, dir, opts)
  local fs = require("@std.fs")
  local built, build_err, build_code = require("luna.cmd.doc.site").build(m, opts)
  if not built then ui.fail("doc", build_err, build_code) end
  local paths = {}
  for path in pairs(built.files) do paths[#paths + 1] = path end
  for path in pairs(built.copies) do paths[#paths + 1] = path end
  table.sort(paths)
  local manifest = dir .. "/_luna/manifest.txt"
  local made, mkdir_err = fs.mkdir(dir, { parents = true })
  if not made and not fs.is_dir(dir) then ui.fail("doc", mkdir_err, "E0001") end
  local now = {}
  for _, path in ipairs(paths) do now[path] = true end
  -- Only what is really inside `dir`: a path through a link out of it
  -- (dist/doc/x -> /elsewhere) is neither removed nor written.
  local real_dir = fs.realpath(dir)
  local function inside(path)
    if path:sub(1, 1) == "/" then return false end
    for part in path:gmatch("[^/]+") do
      if part == ".." then return false end
    end
    local parent = (dir .. "/" .. path):match("^(.*)/[^/]*$")
    while parent and not fs.exists(parent) do parent = parent:match("^(.*)/[^/]*$") end
    local real = parent and fs.realpath(parent)
    local info = fs.lstat(dir .. "/" .. path)
    if info and info.type == "link" then return false end
    return real ~= nil and real_dir ~= nil and (real == real_dir or real:sub(1, #real_dir + 1) == real_dir .. "/")
  end
  for old in ((fs.read(manifest) or "") .. "\n"):gmatch("([^\n]*)\n") do
    if old ~= "" and not now[old] and inside(old) then fs.remove(dir .. "/" .. old) end
  end
  for _, path in ipairs(paths) do
    local text = built.files[path]
    if not text then
      local err
      text, err = fs.read(built.copies[path])
      if not text then ui.fail("doc", err, "E0001") end
    end
    local target = dir .. "/" .. path
    if not inside(path) then ui.fail("doc", t("{path} leads out of the site's directory", { path = target }), "E0001") end
    if fs.read(target) ~= text then
      local ok, err = fs.write(target, text, { parents = true, atomic = true })
      if not ok then ui.fail("doc", err, "E0001") end
    end
  end
  local ok, err = fs.write(manifest, table.concat(paths, "\n") .. "\n", { parents = true, atomic = true })
  if not ok then ui.fail("doc", err, "E0001") end
  local pages = 0
  for _ in pairs(built.files) do pages = pages + 1 end
  return pages
end

-- The options of the site of a project (or of @std).
local function site_options(project, title, out_dir, std, is_std)
  local fs = require("@std.fs")
  local doc = project and project.doc or {}
  local root = project and project.root
  -- In luna's tree, @std's site is luna's: its guides are luna's docs/.
  local luna_docs = is_std and require("luna.cmd.doc.model").std_source()
    and require("luna.internal").prefix() .. "/docs"
  if luna_docs and not fs.is_dir(luna_docs) then luna_docs = nil end
  local opts = {
    title = luna_docs and "luna" or doc.title or title,
    version = is_std and ("luna " .. require("luna.cmd.native").version) or (project and project.package.version),
    dir = require("luna.internal").prefix() .. "/lib/luna/doc",
    root = is_std and std.root or root,
    readme = not is_std and root and fs.is_file(root .. "/README.md") and root .. "/README.md" or nil,
    guides = luna_docs or (not is_std and root and root .. "/" .. (doc.guides or "docs")) or nil,
    std = std,
    std_url = doc.std_url,
    source = doc.source,
    private = doc.private,
    language = doc.language or "en",
    logo = doc.logo,
    favicon = doc.favicon,
    accent = doc.accent,
    css = doc.css,
    theme = doc.theme,
    fonts = doc.fonts,
    examples = doc.examples,
    links = doc.links,
    description = not is_std and project and project.package.description or nil,
  }
  -- @std's reference built next to the project's site: its names link there.
  if not is_std and not opts.std_url and fs.is_file(out_dir .. "/std/index.html") then opts.std_url = "std" end
  return opts
end

-- The `-->` of `line` (a comment's line, or a guide's) given `value`,
-- with the spacing around the arrow kept; nil when it has none.
local function fixed_line(line, value)
  local doctest = require("luna.cmd.doc.doctest")
  local prefix = line:match("^%s*%-%-%-?%s?") or ""
  local rest = line:sub(#prefix + 1)
  local hidden = rest:match("^# ") or ""
  rest = rest:sub(#hidden + 1)
  -- (A CRLF file keeps its line ends.)
  local cr = rest:match("\r$") or ""
  rest = rest:sub(1, #rest - #cr)
  local code = doctest.arrow(rest)
  if not code then return nil end
  local at = rest:find("-->", #code + 1, true)
  local space = rest:match("^%s*", at + 3)
  return prefix .. hidden .. rest:sub(1, at + 2) .. space .. value .. cr
end

-- The levels of the project's lints ([lint.levels]).
local function lint_levels(project)
  return require("luna.cmd.lint.levels").resolve(project and project.lint.levels)
end

-- luna doc's lints of the model (luna.cmd.doc.lints), printed on stderr
-- as luna lint prints them: how many are errors.
local function report_lints(m, project)
  if not project then return 0 end
  local engine = require("luna.cmd.lint.engine")
  local render = require("luna.cmd.diagnostics.render")
  local from_cwd = require("luna.cmd.lib.paths").from_cwd
  local depth = require("@std.tty").colors(io.stderr)
  local errors = 0
  local found = require("luna.cmd.doc.lints").check(m, {
    root = project.root, levels = lint_levels(project), links = project.doc.links,
  })
  for _, d in ipairs(found) do
    local item = engine.item(d)
    if item.level == "error" then errors = errors + 1 end
    io.stderr:write(render.pretty(item, { display = from_cwd(d.file), depth = depth }), "\n")
  end
  io.stderr:flush()
  return errors
end

-- The no-run blocks' diagnostics (luna.cmd.doc.norun), printed on stderr
-- as luna lint prints them: how many are errors.
local function report_norun(m, root, project, guides)
  local engine = require("luna.cmd.lint.engine")
  local render = require("luna.cmd.diagnostics.render")
  local from_cwd = require("luna.cmd.lib.paths").from_cwd
  local depth = require("@std.tty").colors(io.stderr)
  local found, err, code = require("luna.cmd.doc.norun").check(m, {
    root = root,
    levels = lint_levels(project),
    project = project,
    language = t.language,
    private = project and project.doc.private,
    guides = guides,
  })
  if not found then ui.fail("doc", err, code) end
  local errors = 0
  for _, d in ipairs(found) do
    local item = engine.item(d)
    if item.level == "error" then errors = errors + 1 end
    io.stderr:write(render.pretty(item, { display = from_cwd(d.file), depth = depth }), "\n")
  end
  io.stderr:flush()
  return errors
end

-- --check and --fix: the project's doctests, through `luna test`
-- (--doc-only). --fix then writes each value the code gave over the one
-- its `-->` expected.
local function run_doctests(project, fix)
  local fs = require("@std.fs")
  -- A translation without its original is no guide to check.
  local ok, why, why_code = require("luna.cmd.doc.guides").check(project.root .. "/" .. project.doc.guides,
    project.doc.language)
  if not ok then ui.fail("doc", why, why_code) end
  local doctest_level = lint_levels(project)["doctest-failed"]
  if not fix then
    -- The lints of the model, the no-run blocks' checks, then the
    -- doctests (unless allowed).
    local m = project_model(project, false)
    local errors = report_lints(m, project) +
      report_norun(m, project.root, project, project.root .. "/" .. project.doc.guides)
    if doctest_level == "allow" then
      if errors > 0 then os.exit(1) end
      return
    end
    local process = require("@std.process")
    local result = assert(process.run({ require("luna.internal").self_exe(), "test", "--doc-only" }, {
      cwd = project.root, stdout = "inherit", stderr = "inherit",
    }))
    if errors > 0 or (result.code ~= 0 and doctest_level == "deny") then os.exit(1) end
    return
  end
  local process = require("@std.process")
  local internal = require("luna.internal")
  local record = assert(fs.temp_file({ prefix = "luna-doc-fix-" }))
  assert(process.run({ internal.self_exe(), "test", "--doc-only" }, {
    cwd = project.root, stdout = "inherit", stderr = "inherit", env = { LUNA_DOC_FIX = record },
  }))
  local changes = {}
  for pos, value in ((fs.read(record) or "") .. ""):gmatch("([^\t\n]+)\t([^\n]*)\n") do
    local file, line = pos:match("^(.*):(%d+)$")
    if file then
      changes[file] = changes[file] or {}
      changes[file][tonumber(line)] = value
    end
  end
  fs.remove(record)
  local count = 0
  local names = {}
  for file in pairs(changes) do names[#names + 1] = file end
  table.sort(names)
  for _, file in ipairs(names) do
    local path = project.root .. "/" .. file
    local text = fs.read(path)
    if text then
      local lines, n = {}, 0
      for line in (text .. (text:sub(-1) == "\n" and "" or "\n")):gmatch("([^\n]*)\n") do
        n = n + 1
        local value = changes[file][n]
        local new = value and fixed_line(line, value)
        if new and new ~= line then count = count + 1 end
        lines[n] = new or line
      end
      local out = table.concat(lines, "\n") .. (text:sub(-1) == "\n" and "\n" or "")
      if out ~= text then
        local ok, err = fs.write(path, out, { atomic = true })
        if not ok then ui.fail("doc", err, "E0001") end
      end
    end
  end
  io.stdout:write(t("luna doc: {count} example value(s) rewritten", { count = count }), "\n")
  io.stdout:flush()
end

-- --annotate: the ---@param and ---@return lines LuaLS infers for the
-- public functions of `path` (the project's, or `.`), written by the
-- fixes of missing-param-type and missing-return-doc.
local function annotate(project, path)
  local levels = {}
  for name in pairs(lint_levels(project)) do levels[name] = "allow" end
  levels["missing-param-type"], levels["missing-return-doc"] = "warn", "warn"
  local engine = require("luna.cmd.lint.engine")
  local diagnostics, err, code = engine.run({
    paths = { path or (project and project.root) or "." }, project = project, language = t.language, levels = levels,
  })
  if not diagnostics then ui.fail("doc", err, code) end
  local fixable, left = {}, 0
  for _, d in ipairs(diagnostics) do
    if d.fix_insert then fixable[#fixable + 1] = d else left = left + 1 end
  end
  local count, files = require("luna.cmd.lint.fix").run(fixable)
  if not count then ui.fail("doc", files, "E0001") end
  io.stdout:write(t("luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)",
    { count = count, files = files, left = left }), "\n")
  io.stdout:flush()
end

-- The first module of `m` that does not compile, as an error and its
-- code (E01xx), or nil. LuaLS documents what it can read of such a file,
-- so the build says it.
local function uncompiled(m)
  local fs = require("@std.fs")
  local internal = require("luna.internal")
  for _, mod in ipairs(m.modules) do
    local text = fs.read(m.root .. "/" .. mod.file)
    local ok, why = true, nil
    if text then ok, why = internal.compile(text, "@" .. mod.file) end
    if not ok then
      local c = require("luna.cmd.diagnostics.classify").error(why, true)
      if c then return ("%s:%d: %s"):format(c.file or mod.file, c.line or 1, c.text), c.code end
      return why, "E0199"
    end
  end
  return nil
end

-- --serve: the site rebuilt in memory on every change, and served
-- (luna.cmd.doc.serve).
local function serve_site(options, root)
  local fs = require("@std.fs")
  local model = require("luna.cmd.doc.model")
  local std, std_err, std_code = model.std()
  if not std then ui.fail("doc", std_err, std_code) end
  local is_std = options.name == "@std"
  local function build()
    if is_std then
      -- @std's own reference, rebuilt from its sources (or its library).
      local m, err, code = model.std()
      if not m then return nil, err, code end
      local broken, broken_code = uncompiled(m)
      if broken then return nil, broken, broken_code end
      m.private = options.private or false
      return require("luna.cmd.doc.site").build(m, site_options(nil, "@std", "", m, true))
    end
    local project, err, code
    if root then
      project, err, code = config.load(root)
      if not project then return nil, err, code end
    end
    local m
    m, err, code = model.build({ project = project, dir = ".", language = t.language })
    if not m then return nil, err, code end
    local broken, broken_code = uncompiled(m)
    if broken then return nil, broken, broken_code end
    m.private = options.private or (project and project.doc.private) or false
    local title = (project and project.package.name) or "."
    local out = (project and project.root .. "/" .. project.doc.output) or "dist/doc"
    return require("luna.cmd.doc.site").build(m, site_options(project, title, out, std, false))
  end
  local watch = {}
  local function add(path, recursive)
    if fs.exists(path) then watch[#watch + 1] = { path = path, recursive = recursive } end
  end
  if is_std then
    add(model.std_source() or std.root, true)
  elseif root then
    local project = config.load(root)
    add(root .. "/Luna.toml")
    add(root .. "/README.md")
    for _, lang in ipairs(require("luna.cmd.doc.guides").LANGUAGES) do add(root .. "/README." .. lang .. ".md") end
    if project then
      local entry_dir = (root .. "/" .. project.build.entry):match("^(.*)/[^/]*$")
      add(entry_dir, true)
      add(root .. "/" .. (project.doc.guides or "docs"), true)
      for _, dir in ipairs(project.doc.examples or {}) do add(root .. "/" .. dir, true) end
    end
  else
    add(".", true)
  end
  local ok, err, code = require("luna.cmd.doc.serve").run({
    build = build, watch = watch, port = options.port or 4242, out = io.stdout,
  })
  if not ok then ui.fail("doc", err, code == "address_in_use" and "E0713" or "E0001") end
  -- Stopped (INT, TERM): the watcher's task ends with the process.
  os.exit(0)
end

local function doc(options)
  local project
  local root = config.find(".")
  -- Inside luna's own @std sources (src/std), `luna doc` is @std's: its
  -- site goes to luna's build/doc/std, never into the sources.
  do
    local fs = require("@std.fs")
    local source = require("luna.cmd.doc.model").std_source()
    local cwd = fs.realpath(".")
    if not root and source and cwd and (cwd == source or cwd:sub(1, #source + 1) == source .. "/") then
      options.name = options.name or "@std"
      if options.name == "@std" and not options.output and not options.format then
        options.output = require("luna.internal").prefix() .. "/build/doc"
      end
    end
  end
  -- --serve loads the project on every build: a broken Luna.toml is an
  -- error shown in the page, not the end of the server.
  if options.serve then return serve_site(options, root) end
  if root then
    local err, code
    project, err, code = config.load(root)
    if not project then ui.fail("doc", err, code) end
  end
  if options.annotate then return annotate(project, options.name) end
  if options.coverage then
    local coverage = require("luna.cmd.doc.coverage")
    local m = options.name == "@std" and assert(require("luna.cmd.doc.model").std()) or project_model(project, false)
    local rows, total = coverage.compute(m)
    io.stdout:write(coverage.render(rows, total, {
      module = t("module"), docs = t("documented"), examples = t("with examples"), total = t("total"),
    }))
    io.stdout:flush()
    return
  end
  if options.check and options.name == "@std" then
    local std = assert(require("luna.cmd.doc.model").std())
    local luna_docs = require("luna.internal").prefix() .. "/docs"
    if require("luna.cmd.doc.model").std_source() and require("@std.fs").is_dir(luna_docs) then
      local ok, why, why_code = require("luna.cmd.doc.guides").check(luna_docs)
      if not ok then ui.fail("doc", why, why_code) end
    end
    local errors = report_norun(std, std.root, nil)
    -- luna's guides (docs/), in luna's tree.
    local prefix = require("luna.internal").prefix()
    if require("luna.cmd.doc.model").std_source() and require("@std.fs").is_dir(prefix .. "/docs") then
      errors = errors + report_norun({ modules = {}, types = {} }, prefix, nil, prefix .. "/docs")
    end
    if errors > 0 then
      io.stdout:flush()
      local args = { require("luna.internal").self_exe(), "test", "--doc-std" }
      assert(require("@std.process").run(args, { stdout = "inherit", stderr = "inherit" }))
      os.exit(1)
    end
  end
  if (options.check or options.fix) and options.name == "@std" then
    -- @std's examples (each module's docs as luna installs them).
    local args = { require("luna.internal").self_exe(), "test", "--doc-std" }
    local process = require("@std.process")
    local fs = require("@std.fs")
    local record = options.fix and assert(fs.temp_file({ prefix = "luna-doc-fix-" }))
    local result = assert(process.run(args, {
      stdout = "inherit", stderr = "inherit", env = record and { LUNA_DOC_FIX = record } or nil,
    }))
    if record then
      io.stdout:write(fs.read(record) or "")
      fs.remove(record)
    end
    if result.code ~= 0 then os.exit(1) end
    return
  end
  if options.check or options.fix then
    if not project then ui.fail("doc", t("--check and --fix need a project (a Luna.toml here or above)"), "E0712") end
    return run_doctests(project, options.fix)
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
    local fs = require("@std.fs")
    local is_std = name == "@std"
    local out = options.output or ((project and project.root .. "/" .. project.doc.output) or "dist/doc")
    local dir = is_std and out .. "/std" or out
    local m = is_std and std or models[1]
    local title = is_std and "@std" or (project and project.package.name) or "."
    m.private = private
    local errors = not is_std and report_lints(m, project) or 0
    local pages = write_site(m, dir, site_options(not is_std and project or nil, title, out, std, is_std))
    io.stdout:write(t("luna doc: {count} page(s) in {dir}", {
      count = pages, dir = shown(dir) }), "\n")
    io.stdout:flush()
    -- The site is written either way; a denied lint or a module that does
    -- not compile is still a failure (exit code 1).
    local broken, broken_code = uncompiled(m)
    if broken then ui.fail("doc", broken, broken_code) end
    if errors > 0 then os.exit(1) end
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
    check = cli.flag("--check", t("run the examples of the docs (doctests); write nothing")),
    fix = cli.flag("--fix", t("run the examples and write the values the code gives after their -->")),
    annotate = cli.flag("--annotate", t("write the ---@param and ---@return types LuaLS infers (name: a path)")),
    coverage = cli.flag("--coverage", t("how much of the public API has docs and examples, per module")),
    serve = cli.flag("--serve", t("serve the site on localhost, rebuilt and reloaded on every change")),
    port = cli.int("--port", t("with --serve, the first port tried (default 4242)"), { min = 1, max = 65535 }),
  }, function(ctx)
    local f = ctx.flags
    doc({
      name = ctx.args.name,
      private = f.private,
      format = f.format,
      output = f.output,
      check = f.check,
      fix = f.fix,
      annotate = f.annotate,
      coverage = f.coverage,
      serve = f.serve,
      port = f.port,
    })
  end):arg("name", t("a module, function, type or method: greet, greet.hello, User:greeting, fs.read"))
  :example("luna doc", t("the project's site, in [doc] output (dist/doc)"))
  :example("luna doc greet.hello", t("one function, in the terminal"))
  :example("luna doc fs.read", t("the names of @std too"))
  :example("luna doc --format md", t("Markdown, one file per module, in [doc] output"))
  :example("luna doc --check", t("run the examples of the docs, as luna test does"))
  :example("luna doc --annotate src", t("write the types LuaLS infers into src/"))
  :example("luna doc --coverage", t("the share of documented items, per module"))
  :example("luna doc --serve", t("write the docs with the site open in a browser: it reloads on save"))
  :check(function(ctx) return not ctx.flags.port or ctx.flags.serve, t("--port needs --serve") end)
  :exclusive("check", "fix")
  :exclusive("annotate", "check")
  :exclusive("annotate", "fix")
  :epilog(t("Names are the project's first, then @std's. See internals/specs/luna-doc.md."))
