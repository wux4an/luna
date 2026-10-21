-- `luna fmt` (docs/specs/luna-fmt.md): the project's Lua (or the paths
-- given) rewritten in luna's style, Luna.toml's [fmt] over the default;
-- `--check` rewrites nothing and lists what would change; `-` formats
-- stdin to stdout. A file that does not parse, or whose result would not
-- be the same program or not settle, is left as it is and reported.
local cli = require("@std.cli")
local fs = require("@std.fs")
local format = require("luna.cmd.fmt.format")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local ui = require("luna.cmd.lib.ui")

-- Why a file was left alone: its code and its message (literal texts for
-- the catalogs' check).
local PROBLEMS = {
  parse = { "E0901", function(path) return t("{path}: does not parse: left as it is", { path = path }) end },
  broken = { "E0902", function(path)
    return t("{path}: formatted, it would not compile or would do something else: left as it is", { path = path })
  end },
  unstable = { "E0903", function(path)
    return t("{path}: formatting it again kept changing it: left as it is", { path = path })
  end },
}

-- Writes `text` over `file` (through a link, its target), which held
-- `original` when it was read: "changed" when it holds something else
-- now (saved while luna formatted it), nil and a message when it cannot
-- be written. A file its owner may not write is left alone; one with
-- other names (hard links) is written in place, so they all keep it;
-- any other is replaced atomically, keeping its mode.
local function rewrite(file, original, text)
  local target = fs.realpath(file) or file
  local info, err = fs.stat(target)
  if not info then return nil, err end
  if math.floor(tonumber(info.mode, 8) / 128) % 2 == 0 then return nil, t("the file is read-only") end
  if fs.read(target) ~= original then return "changed" end
  if info.links > 1 then return fs.write(target, text) end
  return fs.write(target, text, { atomic = true, mode = info.mode })
end

-- `-`: stdin formatted to stdout (what does not format comes back as it
-- was, and the problem goes to stderr); with `check`, only `-` when it
-- would change.
local function stdin(options, luna, check)
  local text = io.stdin:read("*a") or ""
  local dir, dir_err = fs.temp_dir()
  if not dir then ui.fail("fmt", dir_err, "E0001") end
  local file = dir .. "/stdin.lua"
  local written, write_err = fs.write(file, text)
  if not written then ui.fail("fmt", write_err, "E0001") end
  local results, err = format.files({ file }, options)
  fs.remove(dir, { recursive = true })
  if not results then ui.fail("fmt", err, "E0002") end
  local result = results[file]
  if result.status == "unreadable" then ui.fail("fmt", result.message, "E0001") end
  local problem = PROBLEMS[result.status]
  local formatted = problem and text or format.final(result, luna)
  if check then
    if formatted ~= text then io.stdout:write("-\n") end
  else
    io.stdout:write(formatted)
  end
  io.stdout:flush()
  if problem then
    ui.error(problem[2]("-"), problem[1])
    os.exit(1)
  end
  if check and formatted ~= text then os.exit(1) end
end

-- The values an .editorconfig gives Lua files: its sections that match
-- `x.lua` (`*`, `*.lua`, `*.{lua,…}`, `**.lua`), later ones over earlier.
local function editorconfig_values(text)
  local values, applies = {}, false
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local name = line:match("^%s*%[(.-)%]%s*$")
    if name then
      local list = name:match("^%*%*?%.{(.*)}$")
      applies = name == "*" or name == "**" or name == "*.lua" or name == "**.lua"
      if list then
        for ext in list:gmatch("[^,]+") do
          if ext:match("^%s*(.-)%s*$") == "lua" then applies = true end
        end
      end
    elseif applies then
      local key, value = line:match("^%s*([%w_]+)%s*[=:]%s*(.-)%s*$")
      if key then values[key:lower()] = value:lower() end
    end
  end
  return values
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
    if text ~= wanted and not check then
      local ok, err = fs.write(path, wanted, { atomic = true })
      if not ok then ui.fail("fmt", err, "E0001") end
    end
    return
  end
  local differ = {}
  for key, value in pairs(editorconfig_values(text)) do
    if options[key] and value ~= options[key] then differ[#differ + 1] = key end
  end
  if #differ > 0 then
    table.sort(differ)
    ui.warn(t("{path} is not luna's and says another style for: {keys}",
      { path = from_cwd(path), keys = table.concat(differ, ", ") }), "W0901")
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
  if #options.paths == 1 and options.paths[1] == "-" then return stdin(formatter, luna, options.check) end

  if root then editorconfig(root, formatter, options.check) end
  local paths = #options.paths > 0 and options.paths or { root and from_cwd(root) or "." }
  local files, collect_err = format.collect(paths, root, project and project.fmt.exclude)
  if not files then ui.fail("fmt", collect_err, "E0001") end
  local results, err = format.files(files, formatter)
  if not results then ui.fail("fmt", err, "E0002") end
  local changed, problems = 0, 0
  for _, file in ipairs(files) do
    local result = results[file]
    local problem = PROBLEMS[result.status]
    if result.status == "unreadable" then
      problems = problems + 1
      ui.error(from_cwd(file) .. ": " .. tostring(result.message), "E0001")
    elseif problem then
      problems = problems + 1
      ui.error(problem[2](from_cwd(file)), problem[1])
    else
      local text = format.final(result, luna)
      if text ~= result.original then
        if options.check then
          changed = changed + 1
          io.stdout:write(from_cwd(file), "\n")
        else
          local ok, write_err = rewrite(file, result.original, text)
          if ok == "changed" then
            ui.warn(t("{path} changed while luna formatted it: left as it is", { path = from_cwd(file) }), "W0902")
          elseif ok then
            changed = changed + 1
          else
            problems = problems + 1
            ui.error(from_cwd(file) .. ": " .. tostring(write_err), "E0001")
          end
        end
      end
    end
  end
  if options.check then
    io.stdout:write(t("luna fmt: {changed} of {total} file(s) would change", { changed = changed, total = #files }),
      "\n")
  else
    io.stdout:write(t("luna fmt: {changed} of {total} file(s) formatted", { changed = changed, total = #files }), "\n")
  end
  io.stdout:flush()
  if problems > 0 or (options.check and changed > 0) then os.exit(1) end
end

return cli.command("fmt [paths]...", t("Format Lua code in luna's style (Luna.toml's [fmt])"), {
    check = cli.flag("--check", t("rewrite nothing: list the files that would change, exit 1 if any")),
  }, function(ctx)
    fmt({ paths = ctx.args.paths or {}, check = ctx.flags.check })
  end):arg("paths", t("files and directories (default: the project, or .); - formats stdin to stdout"))
  :example("luna fmt", t("the whole project"))
  :example("luna fmt --check", t("for CI: exit 1 when a file is not formatted"))
  :epilog(t("The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] "
    .. "over it: any option of the formatter, by name. See docs/specs/luna-fmt.md."))
