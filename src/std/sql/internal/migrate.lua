-- @std.sql's migrations (docs/specs/std-sql.md, "Migrations"): files
-- NNNN_name.lua inside the program (an @std.embed file system, any object
-- with list and read, or a plain table), applied in number order, each in
-- its own transaction that takes the database's write lock and re-reads
-- what ran; refusals for changed, missing and out-of-order files. Internal.

local crypto = require("@std.crypto")

local M = {}

local NAME = "^(%d%d%d%d+)_([%w_%-]+)%.lua$"
M.LOCK_TIMEOUT = 60

-- Files ----------------------------------------------------------------------------------

local function add_file(out, base, text, level)
    local number, rest = base:match(NAME)
    if not number then
        if base:match("%.lua$") then
            error(("sql.migrate: %q: migration files are named NNNN_name.lua"):format(base), level + 1)
        end
        return
    end
    if type(text) ~= "string" then error(("sql.migrate: %s: its text expected"):format(base), level + 1) end
    text = text:gsub("\r\n", "\n")
    out[#out + 1] = {name = number .. "_" .. rest, number = tonumber(number), file = base, text = text,
                     checksum = crypto.sha256(text)}
end

---The migrations of `source` (in `dir`), sorted by number. Raises for a
---source that is not one, or a .lua file not named NNNN_name.lua.
function M.files(source, dir, level)
    local out = {}
    local t = type(source)
    local list = (t == "table" or t == "userdata") and source.list
    if type(list) == "function" then
        local entries, message = source:list(dir or "")
        if not entries then error("sql.migrate: listing the migrations: " .. tostring(message), level + 1) end
        for _, e in ipairs(entries) do
            local base = type(e) == "table" and e.name or e
            if type(base) == "string" and not (type(e) == "table" and e.is_dir) then
                base = base:match("[^/]+$")
                if base:match("%.lua$") then
                    local path = (dir and dir ~= "") and (dir .. "/" .. base) or base
                    local text, err = source:read(path)
                    if not text then error(("sql.migrate: %s: %s"):format(path, tostring(err)), level + 1) end
                    add_file(out, base, text, level + 1)
                end
            end
        end
    elseif t == "table" then
        for k, text in pairs(source) do
            if type(k) ~= "string" then error("sql.migrate: a table of file names and texts expected", level + 1) end
            add_file(out, k:match("[^/]+$"), text, level + 1)
        end
    else
        error("sql.migrate: migrations: an @std.embed file system, an object with list and read, or a table", level + 1)
    end
    table.sort(out, function(a, b)
        if a.number ~= b.number then return a.number < b.number end
        return a.name < b.name
    end)
    for i = 2, #out do
        if out[i].name == out[i - 1].name then
            error(("sql.migrate: %s twice"):format(out[i].name), level + 1)
        end
    end
    return out
end

---The migration a file defines (`up`, `down`, `foreign_keys`), loaded
---with `env`'s helpers (and the standard globals, but `require`), or nil
---and why not.
function M.load(file, env)
    local chunk, err = loadstring(file.text, "=" .. file.file)
    if not chunk then return nil, err end
    local scope = {}
    for k, v in pairs(env or {}) do scope[k] = v end
    scope.require = function()
        error("a migration cannot require (a built binary cannot see inside it): pass helpers with env", 2)
    end
    setfenv(chunk, setmetatable(scope, {__index = _G}))
    local ok, m = pcall(chunk)
    if not ok then return nil, tostring(m) end
    if type(m) ~= "table" then return nil, "it must return {up = …, down = …}" end
    for _, key in ipairs({"up", "down"}) do
        local v = m[key]
        if v ~= nil and type(v) ~= "string" and type(v) ~= "function" then
            return nil, key .. ": SQL text or a function expected"
        end
    end
    if m.up == nil then return nil, "no up" end
    return m
end

-- Status -----------------------------------------------------------------------------------

-- What ran: name -> {checksum, at}.
function M.applied_map(rows)
    local map = {}
    for _, r in ipairs(rows) do map[r.name] = {checksum = r.checksum, at = r.at} end
    return map
end

---The report of `files` against what ran: one entry per migration
---(`name`, `applied`, `at`, `problem`), sorted by name.
function M.status(files, applied)
    local entries, seen = {}, {}
    local highest
    for name in pairs(applied) do
        local n = tonumber(name:match("^(%d+)_"))
        if n and (not highest or n > highest) then highest = n end
    end
    for _, f in ipairs(files) do
        seen[f.name] = true
        local a = applied[f.name]
        local e = {name = f.name, applied = a ~= nil, at = a and a.at}
        if a and a.checksum ~= f.checksum then
            e.problem = "applied, and its file changed since"
        elseif not a and highest and f.number < highest then
            e.problem = "pending, numbered below applied ones"
        end
        entries[#entries + 1] = e
    end
    for name, a in pairs(applied) do
        if not seen[name] then
            entries[#entries + 1] = {name = name, applied = true, at = a.at, problem = "applied, and its file is gone"}
        end
    end
    table.sort(entries, function(x, y) return x.name < y.name end)
    return entries
end

return M
