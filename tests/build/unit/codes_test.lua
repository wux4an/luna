-- luna.cmd.diagnostics.codes: the registry of every error, warning and
-- lint luna reports (docs/specs/luna-lint.md), and `luna explain`.
local codes = require("luna.cmd.diagnostics.codes")
local env = require("@std.env")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

test("every entry is complete, in its range and unique", function()
    local seen_code, seen_name, problems = {}, {}, {}
    for _, entry in ipairs(codes.all()) do
        local where = tostring(entry.code)
        if not (type(entry.code) == "string" and entry.code:match("^[EWL]%d%d%d%d$")) then
            problems[#problems + 1] = where .. ": a code like E0101"
        end
        if not (type(entry.name) == "string" and entry.name:match("^[a-z][a-z0-9]*[-a-z0-9]*$")) then
            problems[#problems + 1] = where .. ": a kebab-case name"
        end
        local kind = ({E = "error", W = "warning", L = "lint"})[entry.code:sub(1, 1)]
        if entry.kind ~= kind then problems[#problems + 1] = where .. ": kind " .. tostring(kind) end
        if kind == "lint" and not codes.GROUPS[entry.group] then
            problems[#problems + 1] = where .. ": a lint's group"
        end
        if type(entry.summary) ~= "string" or #entry.summary < 10 then
            problems[#problems + 1] = where .. ": a summary"
        end
        if type(entry.explain) ~= "string" or not entry.explain:find("```lua", 1, true) then
            problems[#problems + 1] = where .. ": an explanation with an example"
        end
        if seen_code[entry.code] then problems[#problems + 1] = where .. ": the code twice" end
        if seen_name[entry.name] then problems[#problems + 1] = where .. ": the name " .. entry.name .. " twice" end
        seen_code[entry.code], seen_name[entry.name] = true, true
    end
    test.eq(problems, {})
end)

test("lookup by code or name, any case", function()
    test.eq(codes.get("E0101").name, "unexpected-symbol")
    test.eq(codes.get("e0101").code, "E0101")
    test.eq(codes.get("unexpected-symbol").code, "E0101")
    test.eq(codes.get("E9999"), nil)
end)

test("the syntax range is there", function()
    for _, code in ipairs({"E0101", "E0102", "E0103", "E0104", "E0105", "E0106", "E0107", "E0108", "E0109",
                           "E0110", "E0111", "E0112", "E0113", "E0199"}) do
        test.ok(codes.get(code), code)
    end
end)

test("luna --explain prints the code, its name and the explanation", function()
    local r = assert(process.run({LUNA, "--explain", "E0103"}))
    test.eq(r.code, 0)
    test.ok(r.stdout:find("^E0103 unfinished%-string: "), r.stdout)
    test.ok(r.stdout:find("```lua", 1, true), r.stdout)
    test.eq(assert(process.run({LUNA, "--explain", "unfinished-string"})).stdout, r.stdout)
    test.eq(assert(process.run({LUNA, "--explain=e0103"})).stdout, r.stdout)
    test.eq(assert(process.run({LUNA, "build", "--explain", "E0103"})).code, 2, "luna's flag, not a command's")
    test.ok(not assert(process.run({LUNA, "build", "--help"})).stdout:find("--explain", 1, true))
    test.ok(assert(process.run({LUNA, "--help"})).stdout:find("--explain <code>", 1, true), "listed in the help")
end)

test("an unknown code: a suggestion, exit code 2", function()
    local r = assert(process.run({LUNA, "--explain", "unfinished-strng"}))
    test.eq(r.code, 2)
    test.ok(r.stderr:find("unfinished-string", 1, true), r.stderr)
end)

test("classify: a message no rule knows keeps its text under E0199 or E0299", function()
    local classify = require("luna.cmd.diagnostics.classify")
    local e = classify.error("main.lua:3: something new near 'x'", true)
    test.eq({e.code, e.file, e.line, e.text}, {"E0199", "main.lua", 3, "something new near 'x'"})
    e = classify.error("main.lua:5: my own error\nstack traceback:\n\tmain.lua:5: in main chunk", false)
    test.eq({e.code, e.line, e.traceback}, {"E0299", 5, "\tmain.lua:5: in main chunk"})
    test.eq(classify.error("cannot open x.lua", true), nil)
end)

test("classify: a re-raised error takes its place from the program's first frame", function()
    local classify = require("luna.cmd.diagnostics.classify")
    local e = classify.error("boom\nstack traceback:\n\t[C]: in function 'error'\n\tstd/async.lua:426: in function 'wait'\n"
        .. "\tsrc/app.lua:12: in main chunk", false)
    test.eq({e.file, e.line}, {"src/app.lua", 12})
end)

test("every error luna's commands print has a code", function()
    local fs = require("@std.fs")
    local missing = {}
    for entry in fs.walk("src/cmd") do
        if entry.type == "file" and entry.name:match("%.lua$") then
            local source = assert(fs.read(entry.path))
            -- A file whose local fail returns its own code (build.conf's).
            local pos = source:find('local function fail%b()%s*\n%s*return nil, [^\n]*"[EW]%d%d%d%d"') and #source + 1 or 1
            while true do
                local at, open = source:find("fail%(", pos)
                if not at then break end
                -- The call's text, to its closing parenthesis.
                local depth, i = 1, open + 1
                while depth > 0 and i <= #source do
                    local c = source:sub(i, i)
                    if c == "(" then depth = depth + 1 elseif c == ")" then depth = depth - 1 end
                    i = i + 1
                end
                local call = source:sub(at, i - 1)
                local definition = source:sub(math.max(1, at - 15), at - 1):find("function [%w_.:]*$")
                if not definition and not call:find('"[EW]%d%d%d%d"') and not call:find("code%)$")
                    and not call:find("^fail%(message, code%)$") then
                    local line = select(2, source:sub(1, at):gsub("\n", "")) + 1
                    missing[#missing + 1] = ("%s:%d: %s"):format(entry.path, line, call:sub(1, 60))
                end
                pos = i
            end
        end
    end
    test.eq(missing, {})
end)

test("every code luna's sources use is in the registry", function()
    local fs = require("@std.fs")
    local unknown = {}
    for entry in fs.walk("src/cmd") do
        if entry.type == "file" and entry.name:match("%.lua$") and not entry.path:find("/codes/", 1, true) then
            for code in assert(fs.read(entry.path)):gmatch('"([EW]%d%d%d%d)"') do
                if not codes.get(code) then unknown[#unknown + 1] = entry.path .. ": " .. code end
            end
        end
    end
    test.eq(unknown, {})
end)

test("luna --explain on a terminal: Markdown drawn with colors; piped: the Markdown itself", function()
    local fs = require("@std.fs")
    local dir = assert(fs.temp_dir())
    local helper = dir .. "/pty_helper"
    assert(process.run({LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c"}))
    local r = assert(process.run({helper, "100", "30", "", "0", LUNA, "--explain", "L2050"},
        {timeout = 60, env = {TERM = "xterm-256color"}}))
    local output = r.stdout:match("^(.*)\n%-%-\nstatus=")
    test.ok(output and output:find("\27[", 1, true), r.stdout)
    test.ok(output:find("│", 1, true) and not output:find("```", 1, true), output)
    local piped = assert(process.run({LUNA, "--explain", "L2050"})).stdout
    test.ok(piped:find("```lua", 1, true) and not piped:find("\27", 1, true), piped)
    fs.remove(dir, {recursive = true})
end)

test("docs/errors.md is the registry's (luna run scripts/errors_md.lua > docs/errors.md)", function()
    local fs = require("@std.fs")
    test.eq(fs.read("docs/errors.md"), require("luna.cmd.diagnostics.index")(), "regenerate docs/errors.md")
end)

test("every lint luna passes to LuaLS is one of its diagnostics (one it lacks would drop every status)", function()
    local fs = require("@std.fs")
    local list = assert(fs.glob("deps/luals-*/script/proto/diagnostic.lua"))
    local text = assert(fs.read(assert(list[1], "LuaLS's sources (xmake fetches them)")))
    local known = {}
    for line in text:gmatch("[^\n]+") do
        local name = line:match("^%s*'([%w-]+)',?%s*$")
        if name then known[name] = true end
    end
    for _, entry in ipairs(codes.all()) do
        local n = tonumber(entry.code:sub(3))
        if entry.kind == "lint" and not entry.retired and n < 50 and entry.code ~= "L1000" then
            test.ok(known[entry.name], entry.code .. " " .. entry.name)
        end
    end
    test.ok(codes.get("L4001").retired)
end)
