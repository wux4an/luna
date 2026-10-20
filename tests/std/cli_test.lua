-- @std.cli (docs/specs/std-cli.md). Programs run with app:test (captured
-- output); prompts and cli.run through child programs, fed by a pipe (no
-- terminal) and by tests/std/tty_data/pty_helper.c (a terminal).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local cli = require("@std.cli")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- The expected text is English: the tests do not follow the user's locale.
for _, name in ipairs({"LC_ALL", "LC_MESSAGES", "LANG"}) do env.unset(name) end

-- The example program of the spec. `log` collects what the commands saw.
local function notes(log)
    log = log or {}
    local app = cli.app("notes", "Keep notes in plain files.", {version = "1.2.0"})
    app:flags {
        dir = cli.path("--dir", "where notes live", {default = "/var/notes", env = "NOTES_TEST_DIR"}),
        verbose = cli.count("-v, --verbose", "more output"),
    }
    app:command("add <text>", "Add a note", {
        tag = cli.strings("-t, --tag", "a tag"),
        priority = cli.int("-p, --priority", "how urgent", {default = 1, min = 1, max = 5}),
        color = cli.choice("--color", "", {"red", "green", "blue"}),
    }, function(ctx)
        log.add = ctx
        ctx:print("added %q", ctx.args.text)
    end):arg("text", "the note"):example("notes add 'buy milk' -t home", "a note with a tag")
    app:command("list", "List notes", {
        limit = cli.int("--limit", "how many", {default = 20, min = 1}),
    }, function(ctx) log.list = ctx end):alias("ls")
    local remote = app:group("remote", "Manage remotes"):section("Remote commands")
    remote:command("add <name> [url]", "Add a remote", function(ctx)
        log.remote_add = ctx
        return 7
    end)
    app:command("sum <n:number>...", "Add numbers", function(ctx)
        local total = 0
        for _, n in ipairs(ctx.args.n) do total = total + n end
        ctx:print("%g", total)
    end)
    app:command("boom", "Fails", function() error("it broke", 0) end):hidden()
    return app, log
end

test.describe("flags", function()
    test("every form: short, long, =, clusters, attached values, --no-, counts and lists", function()
        local app, log = notes()
        local r = app:test({"add", "-vv", "--tag", "a", "-tb", "--tag=c", "-p3", "--color", "red", "--", "-milk"})
        test.eq({r.code, r.stderr, r.stdout}, {0, "", 'added "-milk"\n'})
        test.eq(log.add.flags, {dir = "/var/notes", verbose = 2, tag = {"a", "b", "c"}, priority = 3, color = "red"})
        test.eq({log.add.args, log.add.command}, {{text = "-milk"}, {"add"}})
    end)

    test("booleans and --no-", function()
        local seen
        local app = cli.app("t", "")
        app:command("go", "", {
            force = cli.flag("-f, --force", "overwrite"),
            check = cli.flag("--check", "check first", {default = true}),
        }, function(ctx) seen = ctx.flags end)
        app:test({"go", "-f", "--no-check"})
        test.eq(seen, {force = true, check = false})
        app:test({"go"})
        test.eq(seen, {force = false, check = true})
    end)

    test("types: number, duration, path, file, dir, value", function()
        local seen
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/f.txt", ""))
        local app = cli.app("t", "")
        app:command("go", "", {
            ratio = cli.number("--ratio", ""),
            wait = cli.duration("--wait", ""),
            home = cli.path("--home", ""),
            input = cli.file("--input", ""),
            out = cli.dir("--out", ""),
            version = cli.value("--version-of", "", function(s)
                local major, minor = s:match("^(%d+)%.(%d+)$")
                if not major then return nil, "MAJOR.MINOR expected" end
                return {major = tonumber(major), minor = tonumber(minor)}
            end),
        }, function(ctx) seen = ctx.flags end)
        local r = app:test({"go", "--ratio", "0.5", "--wait", "1m30s", "--home", "~/x", "--input", dir .. "/f.txt",
                            "--out", dir, "--version-of", "2.10"})
        test.eq(r.stderr, "")
        test.eq(seen, {ratio = 0.5, wait = 90, home = assert(env.home()) .. "/x", input = dir .. "/f.txt", out = dir,
                       version = {major = 2, minor = 10}})
        test.eq(app:test({"go", "--input", dir .. "/nope"}).stderr,
                "t go: --input: no such file: " .. dir .. "/nope\nRun 't go --help' for usage.\n")
        test.eq(app:test({"go", "--version-of", "x"}).stderr, "t go: --version-of: MAJOR.MINOR expected\nRun 't go --help' for usage.\n")
        fs.remove(dir, {recursive = true})
    end)

    test("usage errors: exit code 2, the message and a hint", function()
        local cases = {
            {{"add", "--tga", "x"}, "notes add: unknown flag --tga (did you mean --tag?)"},
            {{"add", "-z", "x"}, "notes add: unknown flag -z"},
            {{"ad"}, "notes: unknown command 'ad' (did you mean 'add'?)"},
            {{"add"}, "notes add: missing argument <text>"},
            {{"add", "a", "b"}, "notes add: unexpected argument 'b'"},
            {{"add", "-p", "x", "a"}, 'notes add: -p: "x" is not an integer'},
            {{"add", "-p", "9", "a"}, "notes add: -p: 9 is more than 5"},
            {{"add", "--color", "grean", "a"}, 'notes add: --color: "grean" is not one of red, green, blue (did you mean green?)'},
            {{"add", "--tag"}, "notes add: --tag needs a value"},
            {{"list", "--no-verbose"}, "notes list: unknown flag --no-verbose"},
            {{"sum"}, "notes sum: missing argument <n>"},
            {{"sum", "1", "two"}, 'notes sum: n: "two" is not a number'},
            {{"help", "nope"}, "notes: unknown command 'nope'"},
        }
        for _, case in ipairs(cases) do
            local r = notes():test(case[1])
            test.eq({r.code, r.stdout, r.stderr},
                    {2, "", case[2] .. "\nRun '" .. case[2]:match("^(.-):") .. " --help' for usage.\n"})
        end
    end)

    test("values in layers: flag, environment, default; ctx:source", function()
        local app, log = notes()
        app:test({"list"})
        test.eq({log.list.flags.dir, log.list:source("dir"), log.list:source("limit")}, {"/var/notes", "default", "default"})
        app:test({"list"}, {env = {NOTES_TEST_DIR = "/env"}})
        test.eq({log.list.flags.dir, log.list:source("dir")}, {"/env", "env"})
        app:test({"--dir", "/flag", "list"}, {env = {NOTES_TEST_DIR = "/env"}})
        test.eq({log.list.flags.dir, log.list:source("dir")}, {"/flag", "flag"})
    end)

    test("required flags and lists from the environment", function()
        local seen
        local app = cli.app("r", "")
        app:command("go", "", {
            key = cli.string("--key", "", {required = true}),
            hosts = cli.strings("--host", "", {env = "R_HOSTS"}),
        }, function(ctx) seen = ctx.flags end)
        test.eq(app:test({"go"}).stderr, "r go: missing flag --key\nRun 'r go --help' for usage.\n")
        app:test({"go", "--key", "k"}, {env = {R_HOSTS = "a, b,c"}})
        test.eq(seen, {key = "k", hosts = {"a", "b", "c"}})
    end)

    test("deprecated and hidden flags", function()
        local app = cli.app("d", "")
        app:command("go", "", {
            old = cli.flag("--old", "", {deprecated = "use --new"}),
            secret = cli.flag("--internal", "", {hidden = true}),
        }, function() end)
        test.eq(app:test({"go", "--old"}).stderr, "d go: --old is deprecated: use --new\n")
        local help = app:test({"go", "--help"}).stdout
        assert(not help:find("--old", 1, true) and not help:find("--internal", 1, true), help)
    end)

    test("inherit = false: the app's flag only, not one of its commands'", function()
        local app = cli.app("i", "")
        app:flags({only = cli.string("--only", "the app's own", {inherit = false}), all = cli.flag("--all", "")})
        local seen
        app:command("go", "", {}, function(ctx) seen = ctx.flags end)
        test.ok(app:test({"--help"}).stdout:find("--only", 1, true))
        local help = app:test({"go", "--help"}).stdout
        assert(not help:find("--only", 1, true) and help:find("--all", 1, true), help)
        test.eq(app:test({"go", "--only", "x"}).code, 2)
        app:test({"go", "--all"})
        test.eq(seen.all, true)
    end)
end)

test.describe("config files", function()
    local dir = assert(fs.temp_dir())

    local function app_with(files)
        local seen = {}
        local app = cli.app("cfg", "", {config = files})
        app:flags {region = cli.string("--region", "", {default = "eu", env = "CFG_REGION"})}
        local remote = app:group("remote", "")
        remote:command("add", "", {url = cli.string("--url", ""), port = cli.int("--port", "")},
                       function(ctx) seen.flags, seen.ctx = ctx.flags, ctx end)
        return app, seen
    end

    test("TOML: top-level keys for the app's flags, tables for commands; flag and env win", function()
        assert(fs.write(dir .. "/a.toml", 'region = "us"\n[remote.add]\nurl = "https://x"\nport = 8080\n'))
        local app, seen = app_with(dir .. "/a.toml")
        test.eq(app:test({"remote", "add"}).stderr, "")
        test.eq(seen.flags, {region = "us", url = "https://x", port = 8080})
        test.eq(seen.ctx:source("region"), "config")
        app:test({"remote", "add", "--port", "1"}, {env = {CFG_REGION = "ap"}})
        test.eq({seen.flags.region, seen.flags.port}, {"ap", 1})
    end)

    test("JSON, several files (later ones win), missing files skipped, --config replaces them", function()
        assert(fs.write(dir .. "/b.json", '{"region": "sa", "remote": {"add": {"port": 9}}}'))
        assert(fs.write(dir .. "/c.toml", 'region = "af"\n'))
        local app, seen = app_with({dir .. "/a.toml", dir .. "/missing.toml", dir .. "/b.json"})
        app:test({"remote", "add"})
        test.eq(seen.flags, {region = "sa", url = "https://x", port = 9})
        app:test({"--config", dir .. "/c.toml", "remote", "add"})
        test.eq(seen.flags, {region = "af", config = dir .. "/c.toml"})
    end)

    test("unknown keys and bad values are usage errors that name the file", function()
        assert(fs.write(dir .. "/d.toml", 'regoin = "us"\n'))
        local app = app_with(dir .. "/d.toml")
        test.eq(app:test({"remote", "add"}).stderr,
                ("cfg remote add: %s/d.toml: unknown key 'regoin'\nRun 'cfg remote add --help' for usage.\n"):format(dir))
        assert(fs.write(dir .. "/e.toml", '[remote.add]\nport = "x"\n'))
        app = app_with(dir .. "/e.toml")
        test.eq(app:test({"remote", "add"}).stderr,
                ('cfg remote add: %s/e.toml: port: "x" is not an integer\nRun \'cfg remote add --help\' for usage.\n'):format(dir))
    end)

    fs.remove(dir, {recursive = true})
end)

test.describe("commands", function()
    test("groups, aliases, exit codes, a raised error", function()
        local app, log = notes()
        local r = app:test({"remote", "add", "-v", "origin"})
        test.eq({r.code, log.remote_add.command, log.remote_add.args, log.remote_add.flags.verbose},
                {7, {"remote", "add"}, {name = "origin"}, 1})
        test.eq(app:test({"sum", "1", "2", "3.5"}).stdout, "6.5\n")
        test.eq(app:test({"ls"}).code, 0)
        local boom = app:test({"boom"})
        test.eq({boom.code, boom.stderr}, {1, "notes boom: it broke\n"})
    end)

    test("a group without a command shows its help on stderr, code 2", function()
        local r = notes():test({"remote"})
        test.eq(r.code, 2)
        assert(r.stderr:find("^notes remote: missing command\n\nManage remotes\n\nUsage: notes remote <command> %[options%]"), r.stderr)
    end)

    test("commands made apart (another file) and added", function()
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/hello.lua", [[
local cli = require("@std.cli")
return cli.command("hello [name]", "Say hello", {
    loud = cli.flag("--loud", "shout"),
}, function(ctx)
    local text = "hello " .. (ctx.args.name or "world")
    ctx:print(ctx.flags.loud and text:upper() or text)
end)
]]))
        local hello = assert(loadfile(dir .. "/hello.lua"))()
        local tools = cli.group("tools", "Tools")
        tools:add(hello)
        local app = cli.app("x", "")
        app:add(tools)
        test.eq(app:test({"tools", "hello", "luna", "--loud"}).stdout, "HELLO LUNA\n")
        test.raises(function() cli.app("y", ""):add(hello) end, "hello is already in tools")
        test.raises(function() app:add(cli.group("tools", "")) end, "x already has a command tools")
        fs.remove(dir, {recursive = true})
    end)

    test("ctx:error, ctx:exit, return values", function()
        local app = cli.app("c", "")
        app:command("err", "", function(ctx) ctx:error("no such note: %d", 3) end)
        app:command("exit", "", function(ctx) ctx:exit(4) end)
        app:command("false", "", function() return false end)
        test.eq({app:test({"err"}).code, app:test({"err"}).stderr}, {1, "c err: no such note: 3\n"})
        test.eq({app:test({"exit"}).code, app:test({"false"}).code}, {4, 1})
    end)

    test("hooks: before outer first, after inner first, after even on failure", function()
        local order = {}
        local app = cli.app("h", "")
        app:before(function() order[#order + 1] = "app before" end)
        app:after(function(_, code) order[#order + 1] = "app after " .. code end)
        local g = app:group("g", "")
        g:before(function() order[#order + 1] = "group before" end)
        g:after(function(_, code) order[#order + 1] = "group after " .. code end)
        g:command("ok", "", function() order[#order + 1] = "run" end)
            :before(function() order[#order + 1] = "command before" end)
            :after(function() order[#order + 1] = "command after" end)
        g:command("fail", "", function(ctx) ctx:error("x") end)
        app:test({"g", "ok"})
        test.eq(order, {"app before", "group before", "command before", "run", "command after", "group after 0",
                        "app after 0"})
        order = {}
        app:test({"g", "fail"})
        test.eq(order, {"app before", "group before", "group after 1", "app after 1"})
    end)

    test("flag groups and checks", function()
        local app = cli.app("e", "")
        app:command("export", "", {
            json = cli.flag("--json", ""), yaml = cli.flag("--yaml", ""),
            user = cli.string("--user", ""), password = cli.string("--password", ""),
            from = cli.int("--from", "", {default = 0}), to = cli.int("--to", "", {default = 10}),
        }, function() end)
            :exclusive("json", "yaml"):one_required("json", "yaml"):together("user", "password")
            :check(function(ctx) return ctx.flags.from <= ctx.flags.to, "--from is after --to" end)
        local function err(argv) return (app:test(argv).stderr:match("^[^\n]*")) end
        test.eq(err({"export", "--json", "--yaml"}), "e export: --json and --yaml cannot be used together")
        test.eq(err({"export"}), "e export: one of --json, --yaml is needed")
        test.eq(err({"export", "--json", "--user", "u"}), "e export: --user, --password go together")
        test.eq(err({"export", "--json", "--from", "11"}), "e export: --from is after --to")
        test.eq(app:test({"export", "--yaml", "--user", "u", "--password", "p"}).code, 0)
    end)

    test("passthrough: everything after the command, as given", function()
        local rest
        local app = cli.app("p", "")
        app:command("cc", "C compiler", function(ctx) rest = ctx.rest end):passthrough()
        app:test({"cc", "-O2", "--help", "x.c"})
        test.eq(rest, {"-O2", "--help", "x.c"})
    end)

    test("deprecated commands warn and run", function()
        local app = cli.app("o", "")
        app:command("push", "", function(ctx) ctx:print("pushed") end):deprecated("use sync")
        local r = app:test({"push"})
        test.eq({r.stdout, r.stderr}, {"pushed\n", "o push: deprecated: use sync\n"})
    end)

    test("mistakes in a definition raise", function()
        test.raises(function() cli.command("add <text", "", function() end) end, "invalid argument")
        test.raises(function() cli.command("cp [a] <b>", "", function() end) end, "<b> comes after an optional argument")
        test.raises(function() cli.command("x <a>... <b>", "", function() end) end, "only the last argument")
        test.raises(function() cli.command("x <a:date>", "", function() end) end, "unknown type")
        test.raises(function() cli.int("port", "") end, 'invalid flag name "port"')
        test.raises(function() cli.int("--port", "", {minimum = 1}) end, "unknown option 'minimum'")
        test.raises(function() cli.command("x", "", {a = 1}, function() end) end, "flags[a] is not a flag")
        local app = cli.app("dup", "")
        app:flags {verbose = cli.flag("-v, --verbose", "")}
        app:command("go", "", {loud = cli.flag("-v, --loud", "")}, function() end)
        test.raises(function() app:test({"go"}) end, "-v is declared by")
        local rules = cli.app("rules", "")
        rules:command("go", "", function() end):exclusive("a", "b")
        test.raises(function() rules:test({"go"}) end, "exclusive names an unknown flag a")
    end)
end)

test.describe("help and version", function()
    test("the app's help", function()
        local r = notes():test({"--help"})
        test.eq({r.code, r.stderr}, {0, ""})
        test.eq(r.stdout, table.concat({
            "Keep notes in plain files.",
            "",
            "Usage: notes <command> [options]",
            "",
            "Commands:",
            "  add          Add a note",
            "  list         List notes",
            "  sum          Add numbers",
            "  completion   Print a shell completion script (bash, zsh, fish)",
            "  help         Show the help of a command",
            "",
            "Remote commands:",
            "  remote       Manage remotes",
            "",
            "Options:",
            "  --dir <path>      where notes live (default: /var/notes; env: NOTES_TEST_DIR)",
            "  -v, --verbose...  more output",
            "  -h, --help        show this help",
            "  -V, --version     show the version",
            ""}, "\n"))
    end)

    test("a command's help: arguments, options, global options, aliases, examples, wrapped", function()
        local r = notes():test({"help", "add"}, {width = 60})
        test.eq(r.stdout, table.concat({
            "Add a note",
            "",
            "Usage: notes add [options] <text>",
            "",
            "Arguments:",
            "  text  the note",
            "",
            "Options:",
            "  --color <red|green|blue>",
            "  -p, --priority <int>      how urgent (default: 1)",
            "  -t, --tag <value>...      a tag",
            "  -h, --help                show this help",
            "",
            "Global options:",
            "  --dir <path>              where notes live (default:",
            "                            /var/notes; env: NOTES_TEST_DIR)",
            "  -v, --verbose...          more output",
            "",
            "Examples:",
            "  # a note with a tag",
            "  notes add 'buy milk' -t home",
            ""}, "\n"))
        test.eq(notes():test({"add", "-h"}, {width = 60}).stdout, r.stdout)
        test.eq(notes():test({"ls", "--help"}).stdout:match("Aliases: [^\n]*"), "Aliases: ls")
        test.eq(notes():test({"remote", "add", "--help", "--bogus"}).stdout:match("Usage: [^\n]*"),
                "Usage: notes remote add [options] <name> [url]")
    end)

    test("version", function()
        test.eq(notes():test({"--version"}).stdout, "notes 1.2.0\n")
        test.eq(notes():test({"-V"}).stdout, "notes 1.2.0\n")
    end)
end)

test.describe("themes", function()
    local function small(opts)
        local app = cli.app("t", "A tool.", opts)
        app:command("go <x>", "Go somewhere", {fast = cli.flag("-f, --fast", "quickly")}, function() end)
            :example("t go home")
        app:command("cc", "C compiler", function() end):section("Drop-in tools"):passthrough()
        app:epilog("Tools also answer to their own name.")
        return app
    end

    test("the default theme: the Go prototype's look", function()
        local out = small():test({"--help"}, {colors = 256}).stdout
        test.eq(out, table.concat({
            "\27[3;38;5;245mA tool.\27[0m",
            "",
            "\27[1;36mUsage:\27[0m t <command> [options]",
            "",
            "\27[1;32mCommands:\27[0m",
            "  \27[94mgo\27[0m           \27[3;38;5;245mGo somewhere\27[0m",
            "  \27[94mcompletion\27[0m   \27[3;38;5;245mPrint a shell completion script (bash, zsh, fish)\27[0m",
            "  \27[94mhelp\27[0m         \27[3;38;5;245mShow the help of a command\27[0m",
            "",
            "\27[1;32mDrop-in tools:\27[0m",
            "  \27[94mcc\27[0m           \27[3;38;5;245mC compiler\27[0m",
            "",
            "\27[1;35mOptions:\27[0m",
            "  \27[94m-h, --help\27[0m  \27[3;38;5;245mshow this help\27[0m",
            "",
            "Tools also answer to their own name.",
            ""}, "\n"))
        local go = small():test({"go", "--help"}, {colors = 16}).stdout
        assert(go:find("\27[1;33mExamples:\27[0m", 1, true), go)
        assert(go:find("  \27[94m-f, --fast\27[0m  \27[3;90mquickly\27[0m", 1, true), go)
    end)

    test("errors: the command in the error style, the way out in the description's", function()
        local r = small():test({"go"}, {colors = 16})
        test.eq(r.stderr, "\27[1;31mt go:\27[0m missing argument <x>\n\27[3;90mRun 't go --help' for usage.\27[0m\n")
    end)

    test("a theme of the program's, false, and mistakes", function()
        local out = small({theme = {usage = {fg = "red"}, command = {bold = true}}}):test({"--help"}, {colors = 16}).stdout
        assert(out:find("\n\27%[31mUsage:\27%[0m"), out)
        assert(out:find("  \27[1mgo\27[0m", 1, true), out)
        test.eq(small({theme = false}):test({"--help"}, {colors = 256}).stdout, small():test({"--help"}).stdout)
        test.raises(function() cli.app("x", "", {theme = {title = {bold = true}}}) end, "unknown theme role 'title'")
        test.raises(function() cli.app("x", "", {theme = {usage = {fg = "nope"}}}) end, "invalid color nope")
    end)

    test("environment variables: their own section, and in the man page", function()
        local app = small()
        app:env("T_HOME", "where t keeps its files"):env("T_DEBUG", "not empty: more output")
        local plain = app:test({"--help"}).stdout
        assert(plain:find("\nEnvironment variables:\n  T_HOME   where t keeps its files\n  T_DEBUG  not empty: more output\n\n",
                          1, true), plain)
        local colored = app:test({"--help"}, {colors = 16}).stdout
        assert(colored:find("\27[1;32mEnvironment variables:\27[0m\n  \27[1;35mT_HOME\27[0m   \27[3;90mwhere", 1, true),
               colored)
        assert(app:docs("man"):find(".SH ENVIRONMENT\n.TP\n.B T_HOME\nwhere t keeps its files\n", 1, true))
        test.raises(function() app:env("X") end, "a name and a help text")
    end)

    test("the layout without colors is the same text", function()
        local plain = small():test({"--help"}).stdout
        local tty = require("@std.tty")
        test.eq(tty.strip(small():test({"--help"}, {colors = 16777216}).stdout), plain)
    end)
end)

test.describe("completion", function()
    local function complete(...)
        return notes():test({"__complete", ...}).stdout
    end

    test("commands, flags, values of choices and paths", function()
        test.eq(complete(""), "add\ncompletion\nhelp\nlist\nremote\nsum\n:none\n")
        test.eq(complete("re"), "remote\n:none\n")
        test.eq(complete("remote", ""), "add\nhelp\n:none\n")
        test.eq(complete("add", "--"), "--color\n--dir\n--help\n--priority\n--tag\n--verbose\n:none\n")
        test.eq(complete("add", "--color", "g"), "green\n:none\n")
        test.eq(complete("add", "--color=b"), "--color=blue\n:none\n")
        test.eq(complete("--dir", ""), ":files\n")
        test.eq(complete("ls", "x"), ":none\n")
    end)

    test("custom candidates for arguments and flags", function()
        local app = cli.app("k", "")
        app:command("open <kind>", "", {
            host = cli.string("--host", "", {complete = function(prefix) return {prefix .. "1", "other"} end}),
        }, function() end):complete("kind", {"note", "remote"})
        test.eq(app:test({"__complete", "open", "n"}).stdout, "note\n:none\n")
        test.eq(app:test({"__complete", "open", "--host", "h"}).stdout, "h1\n:none\n")
    end)

    test("scripts for bash, zsh and fish", function()
        local app = notes()
        assert(app:test({"completion", "bash"}).stdout:find("complete -F _notes_complete notes", 1, true))
        assert(app:test({"completion", "zsh"}).stdout:find("#compdef notes", 1, true))
        assert(app:test({"completion", "fish"}).stdout:find("complete -c notes -f -a '(_notes_complete)'", 1, true))
        test.eq(app:completion("bash"), app:test({"completion", "bash"}).stdout)
        local r = app:test({"completion", "tcsh"})
        test.eq({r.code, r.stderr}, {2, "notes completion: unknown shell 'tcsh' (bash, zsh, fish)\n"})
    end)
end)

test.describe("docs", function()
    test("markdown: a section per command with its help", function()
        local md = notes():docs("markdown")
        assert(md:find("^# notes\n\n```\nKeep notes in plain files.\n\nUsage: notes <command>"), md)
        assert(md:find("\n## notes add\n\n```\nAdd a note\n\nUsage: notes add [options] <text>", 1, true), md)
        assert(md:find("\n### notes remote add\n", 1, true), md)
        assert(not md:find("boom", 1, true), md)
    end)

    test("man: a page in section 1", function()
        local man = notes():docs("man")
        assert(man:find('^%.TH "NOTES" 1 "" "notes 1%.2%.0" "User Commands"\n%.SH NAME\nnotes \\%- Keep notes'), man)
        assert(man:find(".SH COMMANDS\n.TP\n.B notes add [options] <text>\nAdd a note\n", 1, true), man)
        assert(man:find("\\-\\-dir <path>", 1, true), man)
    end)
end)

test.describe("low level", function()
    test("tokens", function()
        local kinds = {}
        for tok in cli.tokens({"--a=1", "-bc", "x", "--", "-d"}) do
            kinds[#kinds + 1] = tok.kind .. ":" .. (tok.name or tok.letters or tok.text) .. (tok.value and "=" .. tok.value or "")
        end
        test.eq(kinds, {"long:a=1", "short:bc", "positional:x", "separator:--", "positional:-d"})
    end)

    test("parse: a typed getopt without commands", function()
        local flags = {jobs = cli.int("-j, --jobs", "", {default = 0}), verbose = cli.count("-v", "")}
        local r = assert(cli.parse({"-vv", "-j4", "in.lua", "a", "b"}, flags, "<input> [more]..."))
        test.eq(r, {flags = {jobs = 4, verbose = 2}, args = {input = "in.lua", more = {"a", "b"}}})
        local result, err = cli.parse({"--jbos"}, flags)
        test.eq({result, err}, {nil, {kind = "unknown_flag", message = "unknown flag --jbos (did you mean --jobs?)",
                                      suggestion = "--jobs"}})
        result, err = cli.parse({"x"}, flags)
        test.eq(err.kind, "unexpected_argument")
    end)
end)

test.describe("report", function()
    test("an app prints its usage errors itself", function()
        local seen = {}
        local app = cli.app("x", "", {report = function(err, io)
            seen[#seen + 1] = err
            io.stderr:write("[", err.kind, "] ", err.message, "\n")
            return true
        end})
        app:command("go <n:int>", "", {flag = cli.flag("--flag", "")}, function() end)
        local g = app:group("g", "")
        g:command("in", "", function() end)
        local r = app:test({"go", "--flgg"})
        test.eq({r.code, r.stderr}, {2, "[unknown_flag] unknown flag --flgg (did you mean --flag?)\n"})
        test.eq({seen[1].command, seen[1].suggestion, seen[1].usage}, {"x go", "--flag", "Run 'x go --help' for usage."})
        r = app:test({"g"})
        test.eq(r.code, 2)
        test.eq(seen[2].kind, "missing_command")
        test.ok(seen[2].help:find("Usage: x g", 1, true), seen[2].help)
        r = app:test({"go"})
        test.eq(seen[3].kind, "missing_argument")
    end)

    test("returning false keeps @std.cli's message", function()
        local app = cli.app("x", "", {report = function() return false end})
        app:command("go", "", function() end)
        test.eq(app:test({"go", "--nope"}).stderr, "x go: unknown flag --nope\nRun 'x go --help' for usage.\n")
        test.raises(function() cli.app("x", "", {report = 1}) end, "report")
    end)
end)

test.describe("languages", function()
    local i18n = require("@std.i18n")
    local check = require("@std.i18n.check")
    local ES = {LANG = "es_ES.UTF-8", LC_ALL = false, LC_MESSAGES = false}

    test("errors in the environment's language", function()
        local app = notes()
        local r = app:test({"add"}, {env = ES})
        test.eq({r.code, r.stderr}, {2, "notes add: falta el argumento <text>\nUsa 'notes add --help' para ver el uso.\n"})
        r = app:test({"add", "x", "--priorty", "2"}, {env = ES})
        test.eq(r.stderr, "notes add: opción no válida --priorty (¿quizás --priority?)\n"
            .. "Usa 'notes add --help' para ver el uso.\n")
        r = app:test({"add", "x", "-p", "9"}, {env = {LANG = "fr_FR.UTF-8", LC_ALL = false, LC_MESSAGES = false}})
        test.eq(r.stderr, "notes add: -p: 9 est supérieur à 5\nLancez 'notes add --help' pour l'usage.\n")
        r = app:test({"add"}, {env = {LANG = "C", LC_ALL = false, LC_MESSAGES = false}})
        test.eq(r.stderr, "notes add: missing argument <text>\nRun 'notes add --help' for usage.\n")
    end)

    test("help keeps its shape: the same lines, about as wide", function()
        local app = notes()
        local english = app:test({"--help"}, {env = {LANG = "C", LC_ALL = false, LC_MESSAGES = false}}).stdout
        for _, lang in ipairs({"es", "pt", "fr", "it", "ro", "ca"}) do
            local env = {LANG = lang .. ".UTF-8", LC_ALL = false, LC_MESSAGES = false}
            local translated = app:test({"--help"}, {env = env}).stdout
            test.neq(translated, english, lang)
            local en_lines, lines = {}, {}
            for line in english:gmatch("([^\n]*)\n") do en_lines[#en_lines + 1] = line end
            for line in translated:gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
            test.eq(#lines, #en_lines, lang .. ": lines")
        end
        local es = app:test({"--help"}, {env = ES}).stdout
        assert(es:find("Uso: notes <comando> %[opciones%]\n"), es)
        assert(es:find("\nComandos:\n"), es)
        assert(es:find("%-h, %-%-help +muestra esta ayuda\n"), es)
    end)

    test("the app's translator decides, over the environment", function()
        local app = cli.app("x", "", {i18n = i18n.new({it = {}}, {locale = "it-IT"})})
        app:command("go <n>", "", function() end)
        local r = app:test({"go"}, {env = {LANG = "es_ES.UTF-8"}})
        test.eq(r.stderr, "x go: manca l'argomento <n>\nUsa 'x go --help' per l'uso.\n")
        app = cli.app("x", "", {i18n = i18n.new({it = {}}, {locale = "de"})})
        app:command("go <n>", "", function() end)
        r = app:test({"go"}, {env = {LANG = "es_ES.UTF-8"}})
        test.eq(r.stderr, "x go: missing argument <n>\nRun 'x go --help' for usage.\n", "the app is in English")
        test.raises(function() cli.app("x", "", {i18n = "es"}) end, "i18n")
    end)

    test("tasks running apps at once keep each its language", function()
        local async = require("@std.async")
        local function app_of()
            local app = cli.app("x", "")
            -- The message is made after the wait, while the other task runs.
            app:command("go <n:int>", "", function(ctx)
                async.sleep(0.05)
                ctx:usage_error("late")
            end)
            return app
        end
        local results = {}
        async.group(function(g)
            g:spawn(function()
                async.sleep(0.01)
                results.es = app_of():test({"go", "1"}, {env = {LANG = "es_ES.UTF-8"}}).stderr
            end)
            g:spawn(function()
                results.fr = app_of():test({"go", "2"}, {env = {LANG = "fr_FR.UTF-8"}}).stderr
                async.sleep(0.02)
                results.fr2 = app_of():test({"go", "3"}, {env = {LANG = "fr_FR.UTF-8"}}).stderr
            end)
        end)
        test.ok(results.es:find("Usa 'x go --help'", 1, true), results.es)
        test.ok(results.fr:find("Lancez 'x go --help'", 1, true), results.fr)
        test.ok(results.fr2:find("Lancez 'x go --help'", 1, true), results.fr2)
        -- Nothing stays behind: outside a run, the process's language (none: English).
        test.ok(app_of():test({"go", "4"}).stderr:find("Run 'x go --help'", 1, true))
    end)

    test("docs and help without a translator are in English, whatever LANG says", function()
        local env = require("@std.env")
        env.set("LANG", "es_ES.UTF-8")
        local md = notes():docs("markdown")
        local help = notes():help()
        env.unset("LANG")
        test.ok(md:find("Usage: notes <command>", 1, true), md)
        test.ok(help:find("Usage: notes <command>", 1, true), help)
    end)

    test("the catalogs fit and cover every text", function()
        test.eq(check(dofile("src/std/cli/internal/locales.lua"), {source = "src/std/cli"}), {})
    end)
end)

test.describe("programs", function()
    local dir = assert(fs.temp_dir())

    local function run(source, argv, opts)
        local script = dir .. "/p.lua"
        assert(fs.write(script, 'local cli = require("@std.cli")\n' .. source))
        local cmd = {LUNA, "run", script}
        for _, a in ipairs(argv or {}) do cmd[#cmd + 1] = a end
        return assert(process.run(cmd, opts))
    end

    test("cli.run: a program of one command", function()
        local source = [[
os.exit(cli.run("greet <name>", "Say hello", {
    loud = cli.flag("--loud", "shout"),
}, function(ctx)
    ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
]]
        test.eq(run(source, {"luna"}).stdout, "Hello luna\n")
        test.eq(run(source, {"luna", "--loud"}).stdout, "HELLO luna!\n")
        local help = run(source, {"--help"}).stdout
        assert(help:find("^Say hello\n\nUsage: greet %[options%] <name>\n"), help)
        local r = run(source, {})
        test.eq({r.code, r.stderr}, {2, "greet: missing argument <name>\nRun 'greet --help' for usage.\n"})
    end)

    test("prompts without a terminal read lines", function()
        local r = run([[
print(cli.prompt.input("Name", {default = "luna"}))
print(cli.prompt.input("Age", {check = function(s) return s:match("^%d+$") ~= nil, "a number" end}))
print(cli.prompt.secret("Token"))
print(cli.prompt.confirm("Sure?", true), cli.prompt.confirm("Really?"), cli.prompt.toggle("Cache", false))
print(cli.prompt.number("Port", {integer = true}), table.concat(cli.prompt.list("Tags"), "+"))
print(cli.prompt.select("Color", {"red", "green"}))
local indexes, values = cli.prompt.multiselect("Pick", {"a", "b", "c"})
print(table.concat(indexes, ","), table.concat(values, ","))
print(cli.prompt.select("Color", {"red"}))
print(cli.prompt.input("More"))
]], {}, {stdin = "\nx\ns3cret\n\nyes\nn\n8080\na, b ,c\n2\n3, 1 3\n5\n"})
        test.eq(r.stdout, table.concat({
            "luna", "nil\tcli.prompt.input: a number\tinvalid", "s3cret", "true\ttrue\tfalse", "8080\ta+b+c",
            "2\tgreen", "1,3\ta,c", 'nil\tcli.prompt.select: "5" is not a choice\tinvalid',
            "nil\tcli.prompt.input: end of input\tclosed", ""}, "\n"))
    end)

    test("confirm takes answers without accents and in capitals", function()
        local r = run([[
print(cli.prompt.confirm("a?"), cli.prompt.confirm("b?"), cli.prompt.confirm("c?"), cli.prompt.confirm("d?"))
]], {}, {stdin = "si\nSÍ\nNO\nYes\n", env = {LANG = "es_ES.UTF-8"}})
        test.eq(r.stdout, "true\ttrue\tfalse\ttrue\n")
        r = run([[print(cli.prompt.confirm("a?"), cli.prompt.confirm("b?"))]], {},
            {stdin = "nao\nNÃO\n", env = {LANG = "pt_BR.UTF-8"}})
        test.eq(r.stdout, "false\tfalse\n")
    end)

    test("prompts answer in the user's language", function()
        local r = run([[
print(cli.prompt.confirm("¿Seguro?"), cli.prompt.confirm("¿De verdad?"), cli.prompt.confirm("¿Y esto?"))
]], {}, {stdin = "s\nsí\nno\n", env = {LANG = "es_ES.UTF-8"}})
        test.eq(r.stdout, "true\ttrue\tfalse\n")
        test.eq(r.stderr, "¿Seguro? [s/n] ¿De verdad? [s/n] ¿Y esto? [s/n] ")
    end)

    fs.remove(dir, {recursive = true})
end)

test.describe("on a terminal", function()
    local dir = assert(fs.temp_dir())
    local helper = dir .. "/pty_helper"
    assert(process.run({LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c"}))

    -- The script runs on a pty; input is written once it is in raw mode
    -- (so the terminal never echoes it). -> what it wrote, CRLF as LF.
    local function on_pty(body, input)
        local script = dir .. "/p.lua"
        assert(fs.write(script, 'local cli = require("@std.cli")\nlocal tty = require("@std.tty")\n'
            .. 'local results = {tty.raw(function()\nio.write("\\1"); io.stdout:flush()\n' .. body .. '\nend)}\n'
            .. 'io.write("\\n=", table.concat(results, ","), "\\n")'))
        local r = assert(process.run({helper, "80", "24", input, "0", LUNA, "run", script},
                                     {timeout = 60, env = {TERM = "xterm"}}))
        return (r.stdout:gsub("\r\n", "\n"))
    end

    test("select moves with the arrows and accepts with enter", function()
        local out = on_pty('return cli.prompt.select("Color", {"red", "green", "blue"})', "\27[B\27[B\27[A\r")
        test.eq(out:match("\n=([^\n]*)\n"), "2,green")
    end)

    test("multiselect toggles with space", function()
        local out = on_pty('local i, v = cli.prompt.multiselect("Pick", {"a", "b", "c"})\nreturn table.concat(v, "+")',
                           " \27[B\27[B \r")
        test.eq(out:match("\n=([^\n]*)\n"), "a+c")
    end)

    test("secret is not shown; backspace edits; ctrl+c cancels", function()
        local out = on_pty('return cli.prompt.secret("Token")', "s3x\127cret\r")
        test.eq(out:match("\n=([^\n]*)\n"), "s3cret")
        assert(select(2, out:gsub("s3", "")) == 1, out)
        out = on_pty('return select(3, cli.prompt.secret("Token"))', "ab\3")
        test.eq(out:match("\n=([^\n]*)\n"), "cancelled")
    end)

    test("toggle moves with the arrows", function()
        local out = on_pty('return tostring(cli.prompt.toggle("Cache", false))', "\27[C\r")
        test.eq(out:match("\n=([^\n]*)\n"), "true")
    end)

    test("a missing flag with prompt is asked for", function()
        local out = on_pty([[
local app = cli.app("p", "")
app:command("login", "", {token = cli.string("--token", "API token", {prompt = true, secret = true})},
    function(ctx) ctx:print("token=%s source=%s", ctx.flags.token, ctx:source("token")) end)
return app:run({"login"})
]], "abc\r")
        assert(out:find("token=abc source=prompt", 1, true), out)
        test.eq(out:match("\n=([^\n]*)\n"), "0")
    end)

    fs.remove(dir, {recursive = true})
end)
