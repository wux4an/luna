-- @std.dotenv (docs/specs/std-dotenv.md): .env files with quotes, escapes,
-- comments and ${VAR} expansion, and loading into the environment.
local dotenv = require("@std.dotenv")
local env = require("@std.env")
local fs = require("@std.fs")
local test = require("@std.test")

local function parse(text, opts)
    return assert(dotenv.parse(text, opts or {env = {}}))
end

test.describe("parse", function()
    test("names, export, comments, spaces", function()
        test.eq(parse("A=1\nexport B=2\n# comment\n\n  C = 3  \n"), {A = "1", B = "2", C = "3"})
        test.eq(parse("A=x # comment\nB=x#not\nC=\n"), {A = "x", B = "x#not", C = ""})
        test.eq(parse("A=1\r\nB=2\r\n"), {A = "1", B = "2"})
        test.eq(parse("A=1\nA=2\n"), {A = "2"}, "the last wins")
    end)

    test("quotes and escapes", function()
        test.eq(parse([[A='literal $B \n # x']]), {A = [[literal $B \n # x]]})
        test.eq(parse([[A="tab\tnl\nq\"bs\\dollar\$x"]]), {A = 'tab\tnl\nq"bs\\dollar$x'})
        test.eq(parse([[A="keep \x"]]), {A = [[keep \x]]})
        test.eq(parse('A="multi\nline"\nB=after'), {A = "multi\nline", B = "after"})
        test.eq(parse([[A="x" # comment]]), {A = "x"})
    end)

    test("expansion", function()
        test.eq(parse("PORT=8080\nURL=\"http://localhost:${PORT}/$PORT\"\n"),
            {PORT = "8080", URL = "http://localhost:8080/8080"})
        test.eq(parse("U=${UNSET}|${UNSET:-def}|${UNSET-def}|$5|$\n"), {U = "|def|def|$5|$"})
        test.eq(parse("E=\nA=${E:-def}|${E-def}\n"), {E = "", A = "def|"})
        test.eq(parse("A=${HOME}\n", {env = {HOME = "/home/x"}}), {A = "/home/x"}, "from the environment")
        test.eq(parse("HOME=/mine\nA=${HOME}\n", {env = {HOME = "/home/x"}}), {HOME = "/mine", A = "/mine"},
            "the file first")
        test.eq(parse("A=1\nB='${A}'\n"), {A = "1", B = "${A}"}, "single quotes never expand")
    end)

    test("malformed lines name their line", function()
        for _, c in ipairs({{"A=1\njust text\n", 2}, {"1A=x\n", 1}, {"A='open\n", 1}, {'A="open\nB=2\n', 1},
            {"A='x' y\n", 1}, {"A=${UNCLOSED\n", 1}}) do
            local v, message, code = dotenv.parse(c[1], {env = {}})
            test.eq({v, code}, {nil, "invalid"}, c[1])
            test.ok(message:find("line " .. c[2], 1, true), message)
        end
    end)
end)

test.describe("load", function()
    test("into the environment, without overriding unless asked", function()
        local dir = assert(fs.temp_dir())
        local path = dir .. "/.env"
        assert(fs.write(path, "LUNA_DOTENV_A=from_file\nLUNA_DOTENV_B=b\n"))
        assert(env.set("LUNA_DOTENV_A", "from_env"))
        local vars = assert(dotenv.load(path))
        test.eq(vars, {LUNA_DOTENV_A = "from_file", LUNA_DOTENV_B = "b"})
        test.eq({env.get("LUNA_DOTENV_A"), env.get("LUNA_DOTENV_B")}, {"from_env", "b"})
        assert(dotenv.load(path, {override = true}))
        test.eq(env.get("LUNA_DOTENV_A"), "from_file")
        local v, _, code = dotenv.load(dir .. "/missing.env")
        test.eq({v, code}, {nil, "not_found"})
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("arguments and the alias", function()
        test.raises(function() dotenv.parse(1) end, "string expected")
        test.ok(require("std.dotenv") == dotenv)
    end)
end)
