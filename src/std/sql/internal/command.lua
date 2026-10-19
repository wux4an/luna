-- @std.sql's command (docs/specs/std-sql.md, "The CLI command"): an
-- @std.cli group (`db`) of status, up, down, new and diff over the
-- program's database and its migrations; `new` and `diff` write into
-- `dir` relative to the current directory. Internal.

local cli = require("@std.cli")
local fs = require("@std.fs")

local M = {}

local OPTIONS = {open = true, migrations = true, dir = true, name = true, env = true}

-- The next migration's number: past the embedded ones and the files in `dir`.
local function next_number(files, dir)
    local highest = 0
    for _, f in ipairs(files) do highest = math.max(highest, f.number) end
    for _, name in ipairs(fs.list(dir) or {}) do
        local n = tonumber(name:match("^(%d%d%d%d+)_[%w_%-]+%.lua$") or "")
        if n then highest = math.max(highest, n) end
    end
    return highest + 1
end

-- Writes `text` into a new file of `dir` (never over an existing one).
local function write_new(ctx, dir, number, name, text)
    local path = ("%s/%04d_%s.lua"):format(dir, number, name)
    local file, message = fs.open(path, "x", {parents = true})
    if not file then ctx:error("%s", tostring(message)) end
    local ok, err = file:write(text)
    if ok then ok, err = file:close() end
    if not ok then ctx:error("%s", tostring(err)) end
    return path
end

local function check_name(ctx, name)
    if not name:match("^[%w_%-]+$") then ctx:error("%q: a name of letters, digits, _ and - expected", name) end
end

---The group. `opts`: `open` (a function returning the database),
---`migrations`, `dir` ("migrations"), `name` ("db"), `env`.
function M.command(opts, level)
    if type(opts) ~= "table" then error("sql.command: options: a table expected", level + 1) end
    for k in pairs(opts) do
        if not OPTIONS[k] then error(("sql.command: unknown option '%s'"):format(tostring(k)), level + 1) end
    end
    if type(opts.open) ~= "function" then error("sql.command: open: a function expected", level + 1) end
    if opts.migrations == nil then error("sql.command: migrations expected", level + 1) end
    local dir = opts.dir or "migrations"
    if type(dir) ~= "string" then error("sql.command: dir: a string expected", level + 1) end
    local migrate = require("@std.sql.internal.migrate")

    -- Runs fn(db, files) on a database opened for this command, closed after.
    local function with_db(ctx, fn)
        local db, message = opts.open()
        if not db then ctx:error("%s", tostring(message)) end
        local results = {pcall(fn, db, migrate.files(opts.migrations, dir, 1))}
        db:close()
        if not results[1] then error(results[2], 0) end
        return unpack(results, 2, table.maxn(results))
    end

    local group = cli.group(opts.name or "db", "Database migrations")

    group:command("status", "Show the migrations: applied, pending, refused", function(ctx)
        return with_db(ctx, function(db)
            local applied, pending, problems = 0, 0, 0
            for _, e in ipairs(db:migrations(opts.migrations, {dir = dir})) do
                if e.problem then
                    problems = problems + 1
                    ctx:print("problem  %s: %s", e.name, e.problem)
                elseif e.applied then
                    applied = applied + 1
                    ctx:print("applied  %s  %s", e.name, tostring(e.at))
                else
                    pending = pending + 1
                    ctx:print("pending  %s", e.name)
                end
            end
            ctx:print("%d applied, %d pending, %d with problems", applied, pending, problems)
            return problems == 0 and 0 or 1
        end)
    end)

    group:command("up", "Apply the pending migrations", function(ctx)
        return with_db(ctx, function(db)
            local before = 0
            for _, e in ipairs(db:migrations(opts.migrations, {dir = dir})) do
                if not e.applied then before = before + 1 end
            end
            local ok, message = db:migrate(opts.migrations, {dir = dir, env = opts.env})
            if not ok then ctx:error("%s", tostring(message)) end
            ctx:print(before == 0 and "nothing to apply" or ("applied %d migration(s)"):format(before))
        end)
    end)

    group:command("down [n:int]", "Undo the last n migrations (1)", {
        yes = cli.flag("-y, --yes", "do not ask"),
    }, function(ctx)
        local n = ctx.args.n or 1
        if n < 1 then ctx:error("n: 1 or more expected") end
        if not ctx.flags.yes then
            local answer = cli.prompt.confirm(("Undo the last %d migration(s)?"):format(n), false)
            if answer == nil then ctx:error("no answer: pass --yes to undo without asking") end
            if not answer then return 1 end
        end
        return with_db(ctx, function(db)
            local ok, message = db:migrate(opts.migrations, {dir = dir, env = opts.env, down = n})
            if not ok then ctx:error("%s", tostring(message)) end
            ctx:print("undid %d migration(s)", n)
        end)
    end):arg("n", "how many")

    group:command("new <name>", "Write an empty migration into the directory", function(ctx)
        check_name(ctx, ctx.args.name)
        local files = migrate.files(opts.migrations, dir, 1)
        local path = write_new(ctx, dir, next_number(files, dir), ctx.args.name, table.concat({
            "-- " .. ctx.args.name .. ": `up` makes the change, `down` undoes it.",
            "return {",
            "    up = [[",
            "]],",
            "    down = [[",
            "]],",
            "}",
        }, "\n") .. "\n")
        ctx:print("wrote %s", path)
    end):arg("name", "what it does (add_role)")

    group:command("diff <name>", "Write a migration from the schema's changes", function(ctx)
        check_name(ctx, ctx.args.name)
        return with_db(ctx, function(db, files)
            for _, e in ipairs(db:migrations(opts.migrations, {dir = dir})) do
                if e.problem or not e.applied then
                    ctx:error("%s is %s: apply every migration first (up)", e.name, e.problem or "pending")
                end
            end
            local text, message = db:diff(ctx.args.name)
            if not text then
                ctx:print("%s", tostring(message))
                return 0
            end
            ctx:print("wrote %s", write_new(ctx, dir, next_number(files, dir), ctx.args.name, text))
        end)
    end):arg("name", "what it does (add_role)")

    return group
end

return M
