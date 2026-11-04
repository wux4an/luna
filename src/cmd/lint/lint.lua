-- `luna lint` (internals/specs/luna-lint.md): LuaLS's checks and luna's own
-- lints over the project (or the paths given), each with its code and its
-- level (Clippy's groups, Luna.toml's [lint], -A/-W/-D), printed in rustc's
-- layout, as one line each (--format short) or JSON lines. Exit code 1 when
-- a lint at "deny" fired.
local cli = require("@std.cli")
local codes = require("luna.cmd.diagnostics.codes")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local ui = require("luna.cmd.lib.ui")

-- Every lint: code, name, group, default level, summary.
local function list()
  for _, entry in ipairs(codes.all()) do
    if entry.kind == "lint" and not entry.retired then
      io.stdout:write(("%s  %-26s %-12s %-6s %s\n"):format(entry.code, entry.name, entry.group, entry.level,
        entry.summary))
    end
  end
end

-- luna doc's lints of its model (broken and private links,
-- luna.cmd.doc.lints), in a project whose docs have links: added to
-- LuaLS's, for the files under the paths checked.
local function with_doc_lints(run, diagnostics)
  local project = run.project
  local levels = run.levels
  if not project or (levels["broken-doc-link"] == "allow" and levels["private-doc-link"] == "allow"
      and levels["topics-unknown-item"] == "allow") then
    return diagnostics
  end
  local doc_lints = require("luna.cmd.doc.lints")
  if not doc_lints.likely(project.root) then return diagnostics end
  local m, err, code = require("luna.cmd.doc.model").build({ project = project })
  if not m then ui.fail("lint", err, code) end
  local fs = require("@std.fs")
  local under = {}
  for _, path in ipairs(run.paths) do under[#under + 1] = fs.realpath(path) or fs.absolute(path) end
  for _, d in ipairs(doc_lints.check(m, { root = project.root, levels = run.levels, links = project.doc.links })) do
    for _, dir in ipairs(under) do
      if d.file == dir or d.file:sub(1, #dir + 1) == dir .. "/" then
        diagnostics[#diagnostics + 1] = d
        break
      end
    end
  end
  table.sort(diagnostics, function(a, b)
    if a.file ~= b.file then return a.file < b.file end
    if a.line ~= b.line then return a.line < b.line end
    return a.column < b.column
  end)
  return diagnostics
end

local function lint(options)
  if options.list then return list() end
  local levels = require("luna.cmd.lint.levels")
  local flags = { allow = options.allow, warn = options.warn, deny = options.deny }
  local unknown = levels.unknown(flags)
  if unknown then
    local hint = codes.suggest(unknown)
    ui.fail("lint", t("no such lint or group: {name}{hint}", {
      name = unknown,
      hint = hint and t(" (did you mean {name}?)", { name = hint }) or "",
    }), "E0705")
  end
  local project
  local root = config.find(".")
  if root then
    local err, code
    project, err, code = config.load(root)
    if not project then ui.fail("lint", err, code) end
  end
  if not root and #options.paths == 0 then
    ui.fail("lint", t("no Luna.toml here or above: without paths, luna lint works on a project\n"
      .. "name what to check (luna lint src/ file.lua)"), "E0612")
  end
  local paths = #options.paths > 0 and options.paths or { from_cwd(root) }
  local engine = require("luna.cmd.lint.engine")
  local run = {
    paths = paths,
    project = project,
    language = t.language,
    levels = levels.resolve(project and project.lint.levels, flags),
  }
  local diagnostics, err, code = engine.run(run)
  if not diagnostics then ui.fail("lint", err, code) end
  diagnostics = with_doc_lints(run, diagnostics)
  if options.fix then
    -- The safe fixes, then a new check: what is printed is what is left.
    local count, files_or_err = require("luna.cmd.lint.fix").run(diagnostics)
    if not count then ui.fail("lint", files_or_err, "E0001") end
    if count > 0 then
      if options.format ~= "json" then
        io.stdout:write(t("luna lint: fixed {count} problem(s) in {files} file(s)",
          { count = count, files = files_or_err }), "\n")
      end
      diagnostics, err, code = engine.run(run)
      if not diagnostics then ui.fail("lint", err, code) end
      diagnostics = with_doc_lints(run, diagnostics)
    end
  end

  local render = require("luna.cmd.diagnostics.render")
  local depth = require("@std.tty").colors(io.stdout)
  local errors, warnings, files = 0, 0, {}
  for _, d in ipairs(diagnostics) do
    local display = from_cwd(d.file)
    files[d.file] = true
    local item = engine.item(d)
    if item.level == "error" then errors = errors + 1 else warnings = warnings + 1 end
    if options.format == "short" then
      io.stdout:write(render.short(item, { display = display }), "\n")
    elseif options.format == "json" then
      io.stdout:write(render.json(item, { display = display }), "\n")
    else
      io.stdout:write(render.pretty(item, { display = display, depth = depth }), "\n")
    end
  end
  local file_count = 0
  for _ in pairs(files) do file_count = file_count + 1 end
  if options.format ~= "json" then
    io.stdout:write(t("luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)",
      { errors = errors, warnings = warnings, files = file_count }), "\n")
  end
  io.stdout:flush()
  if errors > 0 then os.exit(1) end
end

return cli.command("lint [paths]...", t("Check Lua code for bugs and style (like Clippy)"), {
    warn = cli.strings("-W, --warn", t("warn for a lint, a code or a group"), { placeholder = "lint" }),
    allow = cli.strings("-A, --allow", t("allow (silence) a lint, a code or a group"), { placeholder = "lint" }),
    deny = cli.strings("-D, --deny", t("make a lint, a code or a group an error (-D warnings: every warning)"),
      { placeholder = "lint" }),
    format = cli.choice("--format", t("pretty (default), short (one line each) or json (one object each)"),
      { "pretty", "short", "json" }),
    list = cli.flag("--list", t("list every lint: code, name, group, default level")),
    fix = cli.flag("--fix", t("apply the fixes lints mark safe, then report what is left")),
  }, function(ctx)
    lint({
      paths = ctx.args.paths or {},
      warn = ctx.flags.warn or {},
      allow = ctx.flags.allow or {},
      deny = ctx.flags.deny or {},
      format = ctx.flags.format or "pretty",
      list = ctx.flags.list,
      fix = ctx.flags.fix,
    })
  end):arg("paths", t("files and directories (default: the project)"))
  :example("luna lint", t("the whole project"))
  :example("luna lint -D warnings src", t("src/, every warning an error (for CI)"))
  :example("luna lint --fix", t("fix what can be fixed safely"))
  :epilog(t("Silence one place with a comment: ---@diagnostic disable-next-line: <name>. "
    .. "Levels for the project go in Luna.toml's [lint.levels]."))
