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
