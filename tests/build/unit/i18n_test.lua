-- luna in other languages (docs/specs/std-i18n.md): the catalogs of
-- src/i18n/ cover every text of src/cmd/ and fit, and luna picks its
-- language from LUNA_LANG, else the system's locale.
local env = require("@std.env")
local check = require("@std.i18n.check")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
-- Every catalog of src/i18n/ (the tests run from the repository's root).
local LANGUAGES = {}
for _, name in ipairs(assert(require("@std.fs").list("src/i18n"))) do
    LANGUAGES[#LANGUAGES + 1] = name:match("^(.+)%.lua$")
end
table.sort(LANGUAGES)

-- luna's output with only these locale variables (the rest of the
-- environment as it is).
local function luna(argv, vars)
    local cmd = {LUNA}
    for _, a in ipairs(argv) do cmd[#cmd + 1] = a end
    local overlay = {LUNA_LANG = false, LC_ALL = false, LC_MESSAGES = false, LANG = false}
    for k, v in pairs(vars or {}) do overlay[k] = v end
    local environment = {}
    for name, value in pairs(env.all()) do environment[name] = value end
    for name, value in pairs(overlay) do environment[name] = value or nil end
    return assert(process.run(cmd, {env = environment, clear_env = true}))
end

local function lines(text)
    local list = {}
    for line in text:gmatch("([^\n]*)\n") do list[#list + 1] = line end
    return list
end

test("the catalogs cover every text of src/cmd and fit", function()
    local catalogs = {}
    for _, lang in ipairs(LANGUAGES) do catalogs[lang] = require("luna.i18n." .. lang) end
    test.eq(check(catalogs, {source = "src/cmd"}), {})
end)

test("the system's locale, LUNA_LANG over it, English without either", function()
    local english = luna({"--help"}).stdout
    assert(english:find("\nUsage: luna <command> %[options%]\n"), english)
    local spanish = luna({"--help"}, {LANG = "es_ES.UTF-8"}).stdout
    assert(spanish:find("\nUso: luna <comando> %[opciones%]\n"), spanish)
    assert(spanish:find("Compila un programa Lua", 1, true), spanish)
    test.eq(luna({"--help"}, {LANG = "C", LUNA_LANG = "es"}).stdout, spanish)
    test.eq(luna({"--help"}, {LANG = "es_ES.UTF-8", LUNA_LANG = "en"}).stdout, english)
    test.eq(luna({"--help"}, {LC_ALL = "fr_FR.UTF-8", LANG = "es_ES.UTF-8"}).stdout,
        luna({"--help"}, {LUNA_LANG = "fr"}).stdout)
end)

-- Wrapped paragraphs may take fewer lines; never more.
test("no help takes more lines than the English", function()
    for _, command in ipairs({{"--help"}, {"build", "--help"}, {"test", "--help"}, {"run", "--help"},
                              {"init", "--help"}}) do
        local english = lines(luna(command).stdout)
        for _, lang in ipairs(LANGUAGES) do
            local translated = lines(luna(command, {LUNA_LANG = lang}).stdout)
            assert(#translated <= #english, ("%s %s: %d lines, %d in English"):format(
                lang, table.concat(command, " "), #translated, #english))
        end
    end
end)

test("the help names the variables that choose the language", function()
    local help = luna({"--help"}).stdout
    assert(help:find("\n  LUNA_LANG +luna's language: en, es, pt, fr, it, ro, ca %(default: LANG%)\n"), help)
    assert(help:find("\n  LANG +the system's language, unless LC_ALL or LC_MESSAGES are set\n"), help)
end)

test("errors in the user's language, the exit codes unchanged", function()
    local r = luna({"build", "--nope"}, {LUNA_LANG = "es"})
    test.eq({r.code, r.stderr}, {2, "error[E0701]: luna build: opción no válida --nope\n"
        .. "   = help: Usa 'luna build --help' para ver el uso.\n   = note: `luna --explain E0701`\n"})
    r = luna({"run", "--clear"}, {LUNA_LANG = "pt"})
    test.eq({r.code, r.stderr}, {2, "error[E0706]: luna run: --clear exige --watch\n"
        .. "   = help: Use 'luna run --help' para ver o uso.\n   = note: `luna --explain E0706`\n"})
end)
