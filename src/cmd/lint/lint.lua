-- `luna lint` (docs/specs/luna-lint.md): LuaLS's checks and luna's own
-- lints over the project (or the paths given), each with its code and its
-- level (Clippy's groups, Luna.toml's [lint], -A/-W/-D), printed in rustc's
-- layout, as one line each (--format short) or JSON lines. Exit code 1 when
-- a lint at "deny" fired.
local cli = require("@std.cli")
local codes = require("luna.cmd.diagnostics.codes")
local config = require("luna.cmd.lib.config")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

-- Every lint: code, name, group, default level, summary.
local function list()
    for _, entry in ipairs(codes.all()) do
        if entry.kind == "lint" then
            io.stdout:write(("%s  %-26s %-12s %-6s %s\n"):format(entry.code, entry.name, entry.group, entry.level,
                entry.summary))
        end
    end
end

local function lint(options)
    if options.list then return list() end
    local levels = require("luna.cmd.lint.levels")
    local flags = {allow = options.allow, warn = options.warn, deny = options.deny}
    local unknown = levels.unknown(flags)
    if unknown then
        local hint = codes.suggest(unknown)
        ui.fail("lint", t("no such lint or group: {name}{hint}", {name = unknown,
            hint = hint and t(" (did you mean {name}?)", {name = hint}) or ""}), "E0705")
    end
    local project
    local root = config.find(".")
    if root then
        local err, code
        project, err, code = config.load(root)
        if not project then ui.fail("lint", err, code) end
    end
    local paths = #options.paths > 0 and options.paths or {root and from_cwd(root) or "."}
    local engine = require("luna.cmd.lint.engine")
    local run = {paths = paths, project = project, language = t.language,
        levels = levels.resolve(project and project.lint.levels, flags)}
    local diagnostics, err, code = engine.run(run)
    if not diagnostics then ui.fail("lint", err, code) end
    if options.fix then
        -- The safe fixes, then a new check: what is printed is what is left.
        local count, files_or_err = require("luna.cmd.lint.fix").run(diagnostics)
        if not count then ui.fail("lint", files_or_err, "E0001") end
        if count > 0 then
            if options.format ~= "json" then
                io.stdout:write(t("luna lint: fixed {count} problem(s) in {files} file(s)",
                    {count = count, files = files_or_err}), "\n")
            end
            diagnostics, err, code = engine.run(run)
            if not diagnostics then ui.fail("lint", err, code) end
        end
    end

    local render = require("luna.cmd.diagnostics.render")
    local depth = require("@std.tty").colors(io.stdout)
    local errors, warnings, files = 0, 0, {}
    for _, d in ipairs(diagnostics) do
        local display = from_cwd(d.file)
        files[d.file] = true
        local level = d.level == "deny" and "error" or "warning"
        if level == "error" then errors = errors + 1 else warnings = warnings + 1 end
        -- LuaLS's message: its first line is the header, the rest a note.
        local header, rest = d.message:match("^([^\n]*)\n(.*)$")
        local item = {level = level, code = d.code, name = d.name, message = header or d.message,
            file = d.file, line = d.line, column = d.column, end_line = d.end_line ~= d.line and d.end_line or nil,
            end_column = d.end_line == d.line and d.end_column or nil, notes = {}}
        if rest then item.notes[#item.notes + 1] = rest end
        if d.code then
            item.notes[#item.notes + 1] = t("`{name}` ({group}): `luna --explain {code}`",
                {name = d.name, group = d.group, code = d.code})
        end
        if options.format == "short" then
            io.stdout:write(render.short(item, {display = display}), "\n")
        elseif options.format == "json" then
            io.stdout:write(render.json(item, {display = display}), "\n")
        else
            io.stdout:write(render.pretty(item, {display = display, depth = depth}), "\n")
        end
    end
    local file_count = 0
    for _ in pairs(files) do file_count = file_count + 1 end
    if options.format ~= "json" then
        io.stdout:write(t("luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)",
            {errors = errors, warnings = warnings, files = file_count}), "\n")
    end
    io.stdout:flush()
    if errors > 0 then os.exit(1) end
end

return cli.command("lint [paths]...", t("Check Lua code for bugs and style (like Clippy)"), {
    warn = cli.strings("-W, --warn", t("warn for a lint, a code or a group"), {placeholder = "lint"}),
    allow = cli.strings("-A, --allow", t("allow (silence) a lint, a code or a group"), {placeholder = "lint"}),
    deny = cli.strings("-D, --deny", t("make a lint, a code or a group an error (-D warnings: every warning)"),
        {placeholder = "lint"}),
    format = cli.choice("--format", t("pretty (default), short (one line each) or json (one object each)"),
        {"pretty", "short", "json"}),
    list = cli.flag("--list", t("list every lint: code, name, group, default level")),
    fix = cli.flag("--fix", t("apply the fixes lints mark safe, then report what is left")),
}, function(ctx)
    lint({paths = ctx.args.paths or {}, warn = ctx.flags.warn or {}, allow = ctx.flags.allow or {},
          deny = ctx.flags.deny or {}, format = ctx.flags.format or "pretty", list = ctx.flags.list,
          fix = ctx.flags.fix})
end):arg("paths", t("files and directories (default: the project, or .)"))
    :example("luna lint", t("the whole project"))
    :example("luna lint -D warnings src", t("src/, every warning an error (for CI)"))
    :example("luna lint --fix", t("fix what can be fixed safely"))
    :epilog(t("Silence one place with a comment: ---@diagnostic disable-next-line: <name>. "
        .. "Levels for the project go in Luna.toml's [lint.levels]."))
