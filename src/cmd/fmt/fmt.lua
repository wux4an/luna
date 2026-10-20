-- `luna fmt` (docs/specs/luna-fmt.md): the project's Lua (or the paths
-- given) rewritten in luna's style, Luna.toml's [fmt] over the default;
-- `--check` rewrites nothing and lists what would change; `-` formats
-- stdin to stdout. A file that does not parse, or whose result would not
-- compile or not settle, is left as it is and reported.
local cli = require("@std.cli")
local config = require("luna.cmd.lib.config")
local fs = require("@std.fs")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

-- Directories never formatted: build outputs and fetched sources at the
-- top of a walked directory, hidden ones anywhere.
local SKIP = {build = true, deps = true}

-- Why a file was left alone: its code and its message (literal texts for
-- the catalogs' check).
local PROBLEMS = {
    parse = {"E0901", function(path) return t("{path}: does not parse: left as it is", {path = path}) end},
    broken = {"E0902", function(path)
        return t("{path}: the formatted text would not compile: left as it is (luna's bug)", {path = path})
    end},
    unstable = {"E0903", function(path)
        return t("{path}: formatting it again kept changing it: left as it is (luna's bug)", {path = path})
    end},
}

-- The Lua files of `paths` (files as given; directories walked), without
-- what `exclude` (relative to `root`) leaves out.
local function collect(paths, root, exclude)
    local excluded = require("luna.cmd.lib.exclude")
    local files, seen = {}, {}
    local function add(file)
        local absolute = fs.absolute(file)
        local rel = root and absolute and absolute:sub(1, #root + 1) == root .. "/" and absolute:sub(#root + 2)
        if absolute and not seen[absolute] and not (rel and excluded(rel, exclude)) then
            seen[absolute] = true
            files[#files + 1] = absolute
        end
    end
    for _, path in ipairs(paths) do
        local info = fs.stat(path)
        if not info then ui.fail("fmt", t("cannot read {path}", {path = path}), "E0001") end
        if info.type ~= "dir" then
            add(path)
        else
            for entry in fs.walk(path, {hidden = false}) do
                if entry.type == "dir" and entry.depth == 1 and SKIP[entry.name] then
                    entry:skip()
                elseif entry.type == "file" and entry.name:match("%.lua$") then
                    add(entry.path)
                end
            end
        end
    end
    table.sort(files)
    return files
end

-- Writes `text` to `file` atomically, keeping its mode; through a link,
-- its target.
local function write(file, text)
    local target = fs.realpath(file) or file
    local info = fs.stat(target)
    local ok, err = fs.write(target, text, {atomic = true, mode = info and info.mode})
    if not ok then ui.fail("fmt", err, "E0001") end
end

-- A file's text in luna's style: the formatter's result (or `original`
-- when it changed nothing), its leading requires sorted when the style
-- says so.
local function final(result, original, luna)
    local text = result.text or original
    if luna.sort_requires then text = require("luna.cmd.fmt.requires")(text) end
    return text
end

-- `-`: stdin formatted to stdout (what does not format comes back as it
-- was, and the problem goes to stderr).
local function stdin(options, luna)
    local text = io.stdin:read("*a") or ""
    local dir = assert(fs.temp_dir())
    local file = dir .. "/stdin.lua"
    assert(fs.write(file, text))
    local results, err = require("luna.cmd.fmt.format").files({file}, options)
    fs.remove(dir, {recursive = true})
    if not results then ui.fail("fmt", err, "E0002") end
    local result = results[file]
    io.stdout:write(PROBLEMS[result.status] and text or final(result, text, luna))
    io.stdout:flush()
    if PROBLEMS[result.status] then
        ui.error(PROBLEMS[result.status][2]("-"), PROBLEMS[result.status][1])
        os.exit(1)
    end
end

-- The project's .editorconfig: luna's own (its header) or none is written
-- from the style (never with --check); one of the project's is left alone,
-- with a warning naming the Lua keys that say another style.
local function editorconfig(root, options, check)
    local style = require("luna.cmd.fmt.style")
    local path = root .. "/.editorconfig"
    local wanted = style.editorconfig(options)
    local text = fs.read(path)
    if not text or text:sub(1, #style.HEADER) == style.HEADER then
        if text ~= wanted and not check then write(path, wanted) end
        return
    end
    -- Keys of the sections that reach Lua files ([*], [*.lua]).
    local section, differ = nil, {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local name = line:match("^%s*%[(.-)%]%s*$")
        if name then
            section = name
        elseif section == "*" or section == "*.lua" then
            local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
            if key and options[key] and value:lower() ~= options[key] then differ[#differ + 1] = key end
        end
    end
    if #differ > 0 then
        table.sort(differ)
        ui.warn(t("{path} is not luna's and says another style for: {keys}",
            {path = from_cwd(path), keys = table.concat(differ, ", ")}), "W0901")
    end
end

local function fmt(options)
    local project
    local root = config.find(".")
    if root then
        local err, code
        project, err, code = config.load(root)
        if not project then ui.fail("fmt", err, code) end
    end
    local style = require("luna.cmd.fmt.style")
    local formatter, luna = style.resolve(project and project.fmt)
    if #options.paths == 1 and options.paths[1] == "-" then return stdin(formatter, luna) end

    if root then editorconfig(root, formatter, options.check) end
    local paths = #options.paths > 0 and options.paths or {root and from_cwd(root) or "."}
    local files = collect(paths, root, project and project.fmt.exclude)
    local results, err = require("luna.cmd.fmt.format").files(files, formatter)
    if not results then ui.fail("fmt", err, "E0002") end
    local changed, problems = 0, 0
    for _, file in ipairs(files) do
        local result = results[file]
        local original = not PROBLEMS[result.status] and fs.read(file)
        local text = original and final(result, original, luna)
        if text and text ~= original then
            changed = changed + 1
            if options.check then io.stdout:write(from_cwd(file), "\n") else write(file, text) end
        elseif PROBLEMS[result.status] then
            problems = problems + 1
            ui.error(PROBLEMS[result.status][2](from_cwd(file)), PROBLEMS[result.status][1])
        end
    end
    if options.check then
        io.stdout:write(t("luna fmt: {changed} of {total} file(s) would change", {changed = changed, total = #files}),
            "\n")
    else
        io.stdout:write(t("luna fmt: {changed} of {total} file(s) formatted", {changed = changed, total = #files}), "\n")
    end
    io.stdout:flush()
    if problems > 0 or (options.check and changed > 0) then os.exit(1) end
end

return cli.command("fmt [paths]...", t("Format Lua code in luna's style (Luna.toml's [fmt])"), {
    check = cli.flag("--check", t("rewrite nothing: list the files that would change, exit 1 if any")),
}, function(ctx)
    fmt({paths = ctx.args.paths or {}, check = ctx.flags.check})
end):arg("paths", t("files and directories (default: the project, or .); - formats stdin to stdout"))
    :example("luna fmt", t("the whole project"))
    :example("luna fmt --check", t("for CI: exit 1 when a file is not formatted"))
    :epilog(t("The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] "
        .. "over it: any option of the formatter, by name. See docs/specs/luna-fmt.md."))
