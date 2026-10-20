-- luna lint's work (docs/specs/luna-lint.md): LuaLS checks the paths with
-- luna's settings (only the lints that are not "allow" run), and each of
-- its diagnostics becomes luna's: a code from the registry, a level from
-- luna.cmd.lint.levels.
local codes = require("luna.cmd.diagnostics.codes")
local fs = require("@std.fs")
local luals = require("luna.cmd.lib.luals")
local t = require("luna.cmd.lib.i18n")

local engine = {}

-- Directories never linted (build outputs, fetched sources, hidden ones).
local IGNORE = {"build", "deps", ".*"}

-- LuaLS's language for its messages, from luna's.
local LUALS_LOCALES = {es = "es-419", pt = "pt-br", ["pt-BR"] = "pt-br", ["zh-CN"] = "zh-cn", ["zh-TW"] = "zh-tw", ja = "ja-jp"}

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
    return {prefix .. "?.lua", prefix .. "lib/?.lua"}
end

---Lints `paths` (files or directories): every diagnostic whose lint is not
---"allow", sorted by file and line, each `{file, line, column, end_line,
---end_column, code, name, group, level, message}`; nil and a message (and
---a code) when LuaLS cannot run.
---@param opts {paths: string[], levels: table<string, string>, project?: table, language?: string, closure?: boolean} `closure`: a file's required modules are reported too
---@return table[]? diagnostics
---@return string? message
---@return string? code
function engine.run(opts)
    local statuses = {}
    for name, level in pairs(opts.levels) do
        -- LuaLS's lints only: it checks this table against the names it
        -- knew before luna's plugin registered its own (xx50+), and would
        -- drop the whole table for one of ours.
        local entry = codes.get(name)
        if tonumber(entry.code:sub(3)) < 50 then statuses[name] = level == "allow" and "None!" or "Any!" end
    end
    local lint = opts.project and opts.project.lint or {}
    local ignore = {}
    for _, dir in ipairs(IGNORE) do ignore[#ignore + 1] = dir end
    for _, pattern in ipairs(lint.exclude or {}) do ignore[#ignore + 1] = pattern end
    local entry_dir = opts.project and (opts.project.root .. "/" .. opts.project.build.entry):match("^(.*)/[^/]*$")
    local found = {}
    for _, path in ipairs(opts.paths) do
        local absolute = fs.absolute(path)
        local info = absolute and fs.stat(absolute)
        if not info then return nil, t("cannot read {path}", {path = path}), "E0611" end
        local dir = info.type == "dir" and absolute or absolute:match("^(.*)/[^/]*$")
        -- luna's own @std (a source tree next to this luna): checked
        -- against its sources, not the installed copy of itself.
        local std = fs.realpath(require("luna.internal").prefix() .. "/src/std")
        local real = absolute and fs.realpath(absolute)
        local std_source = std and real and (real == std or real:sub(1, #std + 1) == std .. "/") and std or nil
        local diagnostics, err = luals.check(absolute, {std_source = std_source,
            paths = module_paths(dir, entry_dir or dir), globals = lint.globals, ignore = ignore,
            statuses = statuses, locale = LUALS_LOCALES[opts.language or ""] or "en-us",
            closure = opts.closure,
        })
        if not diagnostics then return nil, err, "E0002" end
        for _, d in ipairs(diagnostics) do
            local entry = codes.get(d.code)
            local level = entry and opts.levels[entry.name] or "warn"
            if level ~= "allow" then
                d.name, d.code = d.code, entry and entry.code
                d.group, d.level = entry and entry.group, level
                found[#found + 1] = d
            end
        end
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
    local item = {level = d.level == "deny" and "error" or "warning", code = d.code, name = d.name,
        message = header or d.message, file = d.file, line = d.line, column = d.column,
        end_line = d.end_line ~= d.line and d.end_line or nil,
        end_column = d.end_line == d.line and d.end_column or nil, notes = {}}
    if rest then item.notes[#item.notes + 1] = rest end
    if d.code then
        item.notes[#item.notes + 1] = t("`{name}` ({group}): `luna --explain {code}`",
            {name = d.name, group = d.group, code = d.code})
    end
    return item
end

return engine
