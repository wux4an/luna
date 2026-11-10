-- luna lint's work (internals/specs/luna-lint.md): LuaLS checks the paths with
-- luna's settings (only the lints that are not "allow" run), and each of
-- its diagnostics becomes luna's: a code from the registry, a level from
-- luna.cmd.lint.levels.
local fs = require("@std.fs")
local codes = require("luna.cmd.diagnostics.codes")
local excluded = require("luna.cmd.lib.exclude")
local t = require("luna.cmd.lib.i18n")
local luals = require("luna.cmd.lib.luals")

local engine = {}

-- Directories never linted: build outputs and fetched sources at the
-- top of the checked directory (`/`: anchored there), hidden ones anywhere.
local IGNORE = { "/build", "/deps", ".*" }

-- LuaLS's language for its messages, from luna's.
local LUALS_LOCALES = {
  es = "es-419",
  pt = "pt-br",
  ["pt-BR"] = "pt-br",
  ["zh-CN"] = "zh-cn",
  ["zh-TW"] = "zh-tw",
  ja =
  "ja-jp",
}

-- The relative path from directory `from` to directory `to` (both absolute).
local function relative(from, to)
  local a, b = {}, {}
  for part in from:gmatch("[^/]+") do a[#a + 1] = part end
  for part in to:gmatch("[^/]+") do b[#b + 1] = part end
  local i = 1
  while a[i] and b[i] and a[i] == b[i] do i = i + 1 end
  local parts = {}
  for _ = i, #a do parts[#parts + 1] = ".." end
  for j = i, #b do parts[#parts + 1] = b[j] end
  return table.concat(parts, "/")
end

-- Where `require` finds modules, relative to the checked directory: the
-- entry's directory and its lib/ (`luna run`'s rule).
local function module_paths(dir, entry_dir)
  local rel = relative(dir, entry_dir)
  local prefix = rel == "" and "" or rel .. "/"
  return { prefix .. "?.lua", prefix .. "lib/?.lua" }
end

-- The lines of a file (without their line ends), read once per run.
local function lines_of(cache, file)
  local lines = cache[file]
  if not lines then
    lines = {}
    for line in ((require("@std.fs").read(file) or "") .. "\n"):gmatch("([^\n]*)\n") do
      lines[#lines + 1] = (line:gsub("\r$", ""))
    end
    cache[file] = lines
  end
  return lines
end

-- codestyle-check (L6007): luna fmt on the files of `opts.paths` (its
-- rules: [fmt]'s exclude, build/ and deps/ skipped, [lint]'s exclude
-- too), one diagnostic per file it would change, at the first line that
-- would differ. Adds them to `found`; nil and a message when LuaLS cannot
-- run.
local function codestyle(opts, found, level)
  local format = require("luna.cmd.fmt.format")
  local project = opts.project
  local root = project and project.root
  local exclude = {}
  for _, list in ipairs({ project and project.fmt and project.fmt.exclude or {}, project and project.lint and project.lint.exclude or {} }) do
    for _, pattern in ipairs(list) do exclude[#exclude + 1] = pattern end
  end
  local files, err = format.collect(opts.paths, root, exclude)
  if not files then return nil, err end
  local options, luna = require("luna.cmd.fmt.style").resolve(project and project.fmt)
  local results, run_err = format.files(files, options)
  if not results then return nil, run_err end
  local entry = codes.get("codestyle-check")
  for _, file in ipairs(files) do
    local result = results[file]
    if result.status == "ok" or result.status == "unchanged" then
      local text = format.final(result, luna)
      if text ~= result.original then
        local line, at = 1, 1
        while at <= #text and text:sub(at, at) == result.original:sub(at, at) do
          if text:sub(at, at) == "\n" then line = line + 1 end
          at = at + 1
        end
        found[#found + 1] = {
          file = file,
          line = line,
          column = 1,
          end_line = line,
          end_column = 1,
          code = entry.code,
          name = entry.name,
          group = entry.group,
          level = level,
          message = t("luna fmt would change this file from this line on"),
        }
      end
    end
  end
  return true
end

---LuaLS's options (luals.settings') for checking `dir` (absolute) with
---`opts` (engine.run's: levels, project, language): the lints' statuses
---(only LuaLS's lints that are not "allow" run), the directories left
---out, where modules are found (`luna run`'s rule from the project's
---entry), [lint]'s globals and LuaLS's language. luna lsp starts LuaLS
---with the same.
---@param opts {levels: table<string, string>, project?: table, language?: string}
---@param dir string
---@return {build_script?: string, generated?: string, libraries?: string[], paths: string[], globals?: string[], ignore: string[], statuses: table<string, string>, locale: string}
function engine.luals_options(opts, dir)
  local statuses = {}
  for name, level in pairs(opts.levels) do
    -- LuaLS's lints only: it checks this table against the names it
    -- knew before luna's plugin registered its own (xx50+), and would
    -- drop the whole table for one of ours.
    local entry = codes.get(name)
    -- (L1000 is LuaLS's parser errors, which are no diagnostic of its own.)
    local n = tonumber(entry.code:sub(3))
    -- (Lints of luna doc's model are luna's, not LuaLS's.)
    if n < 50 and entry.code ~= "L1000" and not entry.model then
      statuses[name] = level == "allow" and "None!" or "Any!"
    end
  end
  -- codestyle-check is luna fmt itself (below): LuaLS's would read a
  -- project's own .editorconfig and skip what luna fmt checks after.
  statuses["codestyle-check"] = "None!"
  local lint = opts.project and opts.project.lint or {}
  local ignore = {}
  for _, d in ipairs(IGNORE) do ignore[#ignore + 1] = d end
  for _, pattern in ipairs(lint.exclude or {}) do ignore[#ignore + 1] = pattern end
  local root = opts.project and opts.project.root
  local entry_dir = root and opts.project.build.entry and (root .. "/" .. opts.project.build.entry):match("^(.*)/[^/]*$")
  -- What build.lua generated, as the last run left it (internals/specs/build-script.md).
  local generated = root and root .. "/.luna/build/modules"
  -- The build script gets @std.build's types, and no other file does.
  local script = opts.project and require("luna.cmd.build.script").path(opts.project)
  -- The locked dependencies' modules (internals/specs/dependencies.md): `.luna/deps/<package>`, made to
  -- match Luna.lock without the network (nothing is fetched for a lint).
  local libraries
  if root and fs.is_file(root .. "/Luna.lock") then
    local deps = require("luna.cmd.deps.project")
    pcall(deps.ensure, root, { offline = true })
    libraries = {}
    for _, template in ipairs(deps.templates(root, true)) do
      local dir = template:match("^(.*)/%?%.lua$")
      if dir and fs.is_dir(dir) then libraries[#libraries + 1] = dir end
    end
  end
  return {
    build_script = script and script:sub(#root + 2) or nil,
    generated = generated and fs.is_dir(generated) and generated or nil,
    libraries = libraries,
    paths = module_paths(dir, entry_dir or dir),
    globals = lint.globals,
    ignore = ignore,
    statuses = statuses,
    locale = LUALS_LOCALES[opts.language or ""] or "en-us",
  }
end

---A LuaLS diagnostic's name as luna's: its registry entry and level.
---A name the registry does not have is one of LuaLS's parser errors
---(miss-symbol, miss-end…): L1000 parse-error.
---@param name string
---@param levels table<string, string>
---@return table entry
---@return string level
function engine.classify(name, levels)
  local entry = codes.get(name) or codes.get("parse-error")
  return entry, levels[entry.name] or "deny"
end

---Lints `paths` (files or directories): every diagnostic whose lint is not
---"allow", sorted by file and line, each `{file, line, column, end_line,
---end_column, code, name, group, level, message, fix}` (columns in bytes); nil and a message (and
---a code) when LuaLS cannot run.
---@param opts {paths: string[], levels: table<string, string>, project?: table, language?: string, closure?: boolean, timeout?: number} `closure`: a file's required modules are reported too; `timeout`: seconds for LuaLS
---@return table[]? diagnostics
---@return string? message
---@return string? code
function engine.run(opts)
  local lint = opts.project and opts.project.lint or {}
  local root = opts.project and opts.project.root
  local found, seen, sources = {}, {}, {}
  for _, path in ipairs(opts.paths) do
    local absolute = fs.absolute(path)
    local info = absolute and fs.stat(absolute)
    if not info then return nil, t("cannot read {path}", { path = path }), "E0611" end
    local dir = info.type == "dir" and absolute or absolute:match("^(.*)/[^/]*$")
    -- luna's own @std (a source tree next to this luna): checked
    -- against its sources, not the installed copy of itself.
    local std = fs.realpath(require("luna.internal").prefix() .. "/src/std")
    local real = absolute and fs.realpath(absolute)
    local std_source = std and real and (real == std or real:sub(1, #std + 1) == std .. "/") and std or nil
    -- In a project the workspace is its root (luals.check's `root`):
    -- modules are found from there, for src/, tests/ and lib/ alike. Not
    -- for @std's own sources, even in luna's own project: that tree is the
    -- workspace of its check, not the whole repository.
    if root and not std_source and (dir == root or dir:sub(1, #root + 1) == root .. "/") then dir = root end
    local check = engine.luals_options(opts, dir)
    check.std_source, check.closure, check.root, check.timeout = std_source, opts.closure, root, opts.timeout
    -- A module or a file of @std: the rest of its sources are the library
    -- (the tree itself is the workspace of its own check).
    check.std_library = std_source ~= nil and real ~= std_source
    local diagnostics, err = luals.check(absolute, check)
    if not diagnostics then return nil, err, "E0002" end
    for _, d in ipairs(diagnostics) do
      local entry, level = engine.classify(d.code, opts.levels)
      local rel = root and d.file:sub(1, #root + 1) == root .. "/" and d.file:sub(#root + 2)
      local key = ("%s:%d:%d:%s:%s"):format(d.file, d.line, d.column, d.code, d.message)
      if level ~= "allow" and not seen[key] and not (rel and excluded(rel, lint.exclude)) then
        seen[key] = true
        d.name = entry.code == "L1000" and "parse-error" or d.code
        d.code, d.group, d.level = entry.code, entry.group, level
        require("luna.cmd.lint.columns").convert(d, lines_of(sources, d.file))
        found[#found + 1] = d
      end
    end
  end
  local style_level = opts.levels["codestyle-check"]
  if style_level and style_level ~= "allow" then
    local ok, err = codestyle(opts, found, style_level)
    if not ok then return nil, err, "E0002" end
  end
  table.sort(found, function(a, b)
    if a.file ~= b.file then return a.file < b.file end
    if a.line ~= b.line then return a.line < b.line end
    return a.column < b.column
  end)
  return found
end

---A diagnostic of `engine.run` as luna.cmd.diagnostics.render takes it:
---its level as error or warning, LuaLS's message (its first line the
---header, the rest a note) and a note with the lint's name and code.
---@param d table
---@return table
function engine.item(d)
  local header, rest = d.message:match("^([^\n]*)\n(.*)$")
  local item = {
    level = d.level == "deny" and "error" or "warning",
    code = d.code,
    name = d.name,
    message = header or d.message,
    file = d.file,
    line = d.line,
    column = d.column,
    end_line = d.end_line ~= d.line and d.end_line or nil,
    end_column = d.end_line == d.line and d.end_column or nil,
    notes = {},
  }
  if rest then item.notes[#item.notes + 1] = rest end
  if d.code then
    item.notes[#item.notes + 1] = t("`{name}` ({group}): `luna --explain {code}`",
      { name = d.name, group = d.group, code = d.code })
  end
  return item
end

return engine
