-- luna lint's work (docs/specs/luna-lint.md): LuaLS checks the paths with
-- luna's settings (only the lints that are not "allow" run), and each of
-- its diagnostics becomes luna's: a code from the registry, a level from
-- luna.cmd.lint.levels.
local codes = require("luna.cmd.diagnostics.codes")
local fs = require("@std.fs")
local luals = require("luna.cmd.lib.luals")
local t = require("luna.cmd.lib.i18n")

local engine = {}

-- Directories never linted: build outputs and fetched sources at the
-- top of the checked directory (`/`: anchored there), hidden ones anywhere.
local IGNORE = {"/build", "/deps", ".*"}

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

-- A pattern of `[lint] exclude` (gitignore's, simplified) as a Lua
-- pattern: `*` within a name, `?` one character, `**` any depth.
local function glob(p)
    return (p:gsub("[%^%$%(%)%%%.%[%]%+%-]", "%%%0"):gsub("%*%*/?", "\1"):gsub("%*", "[^/]*"):gsub("%?", "[^/]")
        :gsub("\1", ".-"))
end

-- Whether `rel` (a path relative to the project's root) is under one of
-- `[lint] exclude`'s patterns: one with a `/` is anchored at the root
-- (`src/vendor`), one without matches any name (`vendor`, `*.gen.lua`).
local function excluded(rel, patterns)
    for _, p in ipairs(patterns or {}) do
        p = p:gsub("^/", ""):gsub("/%*%*$", ""):gsub("/$", "")
        local pattern = glob(p)
        if p:find("/", 1, true) then
            if rel:match("^" .. pattern .. "$") or rel:match("^" .. pattern .. "/") then return true end
        else
            for part in rel:gmatch("[^/]+") do
                if part:match("^" .. pattern .. "$") then return true end
            end
        end
    end
    return false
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

---Lints `paths` (files or directories): every diagnostic whose lint is not
---"allow", sorted by file and line, each `{file, line, column, end_line,
---end_column, code, name, group, level, message, fix}` (columns in bytes); nil and a message (and
---a code) when LuaLS cannot run.
---@param opts {paths: string[], levels: table<string, string>, project?: table, language?: string, closure?: boolean, timeout?: number} `closure`: a file's required modules are reported too; `timeout`: seconds for LuaLS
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
        -- (L1000 is LuaLS's parser errors, which are no diagnostic of its own.)
        local n = tonumber(entry.code:sub(3))
        if n < 50 and entry.code ~= "L1000" then statuses[name] = level == "allow" and "None!" or "Any!" end
    end
    local lint = opts.project and opts.project.lint or {}
    local ignore = {}
    for _, dir in ipairs(IGNORE) do ignore[#ignore + 1] = dir end
    for _, pattern in ipairs(lint.exclude or {}) do ignore[#ignore + 1] = pattern end
    local root = opts.project and opts.project.root
    local entry_dir = root and (root .. "/" .. opts.project.build.entry):match("^(.*)/[^/]*$")
    local found, seen, sources = {}, {}, {}
    for _, path in ipairs(opts.paths) do
        local absolute = fs.absolute(path)
        local info = absolute and fs.stat(absolute)
        if not info then return nil, t("cannot read {path}", {path = path}), "E0611" end
        local dir = info.type == "dir" and absolute or absolute:match("^(.*)/[^/]*$")
        -- In a project the workspace is its root (luals.check's `root`):
        -- modules are found from there, for src/, tests/ and lib/ alike.
        if root and (dir == root or dir:sub(1, #root + 1) == root .. "/") then dir = root end
        -- luna's own @std (a source tree next to this luna): checked
        -- against its sources, not the installed copy of itself.
        local std = fs.realpath(require("luna.internal").prefix() .. "/src/std")
        local real = absolute and fs.realpath(absolute)
        local std_source = std and real and (real == std or real:sub(1, #std + 1) == std .. "/") and std or nil
        local diagnostics, err = luals.check(absolute, {std_source = std_source,
            paths = module_paths(dir, entry_dir or dir), globals = lint.globals, ignore = ignore,
            statuses = statuses, locale = LUALS_LOCALES[opts.language or ""] or "en-us",
            closure = opts.closure, root = root, timeout = opts.timeout,
        })
        if not diagnostics then return nil, err, "E0002" end
        for _, d in ipairs(diagnostics) do
            -- A name the registry does not have is one of LuaLS's parser
            -- errors (miss-symbol, miss-end…): L1000 parse-error.
            local entry = codes.get(d.code) or codes.get("parse-error")
            local level = opts.levels[entry.name] or "deny"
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
