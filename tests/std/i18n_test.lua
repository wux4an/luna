-- @std.i18n (docs/specs/std-i18n.md). The plural rules are checked against
-- CLDR's own samples: build/cldr/plurals.xml, fetched through
-- scripts/deps.lock (tests run from the repository's root).
local i18n = require("@std.i18n")
local check = require("@std.i18n.check")
local test = require("@std.test")

local PLURALS = "build/cldr/plurals.xml"

-- "2~16" and "0.0~1.5" expanded, as strings with the endpoints' decimals;
-- "…" dropped.
local function expand(list)
    local samples = {}
    for item in list:gmatch("[^,]+") do
        item = item:match("^%s*(.-)%s*$")
        local lo, hi = item:match("^([%d.]+)~([%d.]+)$")
        if lo then
            local decimals = #(lo:match("%.(%d+)$") or "")
            local from, to = tonumber((lo:gsub("%.", ""))), tonumber((hi:gsub("%.", "")))
            for k = from, to do
                if decimals == 0 then
                    samples[#samples + 1] = tostring(k)
                else
                    local digits = ("%0" .. (decimals + 1) .. "d"):format(k)
                    samples[#samples + 1] = digits:sub(1, -decimals - 1) .. "." .. digits:sub(-decimals)
                end
            end
        elseif item ~= "…" and item ~= "" then
            samples[#samples + 1] = item
        end
    end
    return samples
end

-- {tags = {...}, counts = {{count, samples}, ...}} per group of plurals.xml.
local function cldr_groups()
    local file = assert(io.open(PLURALS, "rb"))
    local content = file:read("*a")
    file:close()
    local groups = {}
    local cardinal = assert(content:match('<plurals type="cardinal">(.-)</plurals>'))
    for tags, body in cardinal:gmatch('<pluralRules locales="([^"]*)">(.-)</pluralRules>') do
        local group = {tags = {}, counts = {}}
        for tag in tags:gmatch("%S+") do group.tags[#group.tags + 1] = (tag:gsub("_", "-")) end
        for count, rule in body:gmatch('<pluralRule count="(%w+)">(.-)</pluralRule>') do
            local samples = {}
            for _, kind in ipairs({"integer", "decimal"}) do
                local list = rule:match("@" .. kind .. "%s+([^@]*)")
                if list then
                    for _, s in ipairs(expand(list)) do samples[#samples + 1] = s end
                end
            end
            group.counts[#group.counts + 1] = {count = count, samples = samples}
        end
        groups[#groups + 1] = group
    end
    return groups
end

test.describe("plural rules", function()
    local groups = cldr_groups()

    test("every CLDR group is here", function()
        local samples = 0
        for _, group in ipairs(groups) do
            for _, entry in ipairs(group.counts) do samples = samples + #entry.samples end
        end
        test.ok(#groups >= 40, ("%d groups"):format(#groups))
        test.ok(samples > 2000, ("%d samples"):format(samples))
    end)

    for _, group in ipairs(groups) do
        test(table.concat(group.tags, " "), function()
            local wrong = {}
            for _, tag in ipairs(group.tags) do
                for _, entry in ipairs(group.counts) do
                    for _, sample in ipairs(entry.samples) do
                        local got = i18n.plural(tag, sample)
                        if got ~= entry.count then
                            wrong[#wrong + 1] = ("%s %s: %s, expected %s"):format(tag, sample, tostring(got), entry.count)
                        end
                        -- An integer sample also as a Lua number.
                        if sample:match("^%d+$") and i18n.plural(tag, tonumber(sample)) ~= entry.count then
                            wrong[#wrong + 1] = ("%s %s (number): %s"):format(tag, sample, tostring(i18n.plural(tag, tonumber(sample))))
                        end
                    end
                end
            end
            test.eq(wrong, {})
        end)
    end

    test("a region falls back to its language, an unknown language to other", function()
        test.eq(i18n.plural("es-PA", 1), "one")
        test.eq(i18n.plural("es_PA", 2), "other")
        test.eq(i18n.plural("pt-BR", 0), "one")
        test.eq(i18n.plural("pt-PT", 0), "other")
        test.eq(i18n.plural("xx", 1), "other")
    end)

    test("operands of decimal strings and numbers", function()
        test.eq(i18n.plural("en", "1"), "one")
        test.eq(i18n.plural("en", "1.0"), "other") -- v = 1: "1.0 files"
        test.eq(i18n.plural("en", 1.5), "other")
        test.eq(i18n.plural("fr", "1c6"), "many")
        test.eq(i18n.plural("ru", -21), "one")
    end)

    test("not a number raises", function()
        test.raises(function() i18n.plural("en", "one") end, "i18n.plural")
        test.raises(function() i18n.plural("en", 0 / 0) end, "i18n.plural")
        test.raises(function() i18n.plural(1, 1) end, "i18n.plural")
    end)
end)

local env = require("@std.env")

-- Runs fn with the locale variables set as given (nil unsets), then
-- restores them.
local function with_env(vars, fn)
    local names = {"LC_ALL", "LC_MESSAGES", "LANG"}
    local saved = {}
    for _, name in ipairs(names) do saved[name] = os.getenv(name) end
    for _, name in ipairs(names) do
        if vars[name] then env.set(name, vars[name]) else env.unset(name) end
    end
    local ok, err = pcall(fn)
    for _, name in ipairs(names) do
        if saved[name] then env.set(name, saved[name]) else env.unset(name) end
    end
    if not ok then error(err, 0) end
end

local ES = {
    ["Hello, {name}!"] = "¡Hola, {name}!",
    ["{n} file"] = {one = "{n} archivo", other = "{n} archivos"},
    ["Saved."] = "Listo.",
}

test.describe("the user's locale", function()
    test("LC_ALL, then LC_MESSAGES, then LANG", function()
        with_env({LANG = "es_PA.UTF-8"}, function() test.eq(i18n.locale(), {"es-PA", "es"}) end)
        with_env({LANG = "es_PA.UTF-8", LC_MESSAGES = "fr_FR.UTF-8"}, function()
            test.eq(i18n.locale(), {"fr-FR", "fr"})
        end)
        with_env({LANG = "es_PA.UTF-8", LC_MESSAGES = "fr_FR", LC_ALL = "pt_BR.UTF-8@x"}, function()
            test.eq(i18n.locale(), {"pt-BR", "pt"})
        end)
        with_env({LANG = "it"}, function() test.eq(i18n.locale(), {"it"}) end)
    end)

    test("from another environment", function()
        local vars = {LANG = "ro_RO.UTF-8"}
        test.eq(i18n.locale(function(name) return vars[name] end), {"ro-RO", "ro"})
    end)

    test("C, POSIX, nothing or garbage: no preference", function()
        with_env({LANG = "C.UTF-8"}, function() test.eq(i18n.locale(), {}) end)
        with_env({LANG = "POSIX"}, function() test.eq(i18n.locale(), {}) end)
        with_env({}, function() test.eq(i18n.locale(), {}) end)
        with_env({LANG = "../../x"}, function() test.eq(i18n.locale(), {}) end)
        -- An empty LC_ALL does not hide LANG (POSIX).
        with_env({LC_ALL = "", LANG = "es"}, function() test.eq(i18n.locale(), {"es"}) end)
    end)
end)

test.describe("translating", function()
    test("a catalog for the locale, placeholders filled", function()
        local t = i18n.new({es = ES}, {locale = "es-PA"})
        test.eq(t("Hello, {name}!", {name = "Ana"}), "¡Hola, Ana!")
        test.eq(t("Saved."), "Listo.")
        test.eq(t.locale, "es-PA")
        test.eq(t.language, "es")
    end)

    test("the source when nothing matches, or the user prefers it", function()
        local t = i18n.new({es = ES}, {locale = {"de-DE", "de"}})
        test.eq(t("Hello, {name}!", {name = "Ana"}), "Hello, Ana!")
        test.eq(t.language, "en")
        t = i18n.new({es = ES}, {locale = {"en-GB", "es"}})
        test.eq(t("Saved."), "Saved.")
        test.eq(t.locale, "en-GB")
        test.eq(t.language, "en")
        t = i18n.new({en = {["Saved."] = "Done."}, es = ES}, {locale = "en"})
        test.eq(t("Saved."), "Saved.", "the source language's text is the code's")
    end)

    test("the user's later choices count", function()
        local t = i18n.new({es = ES}, {locale = {"de", "es-MX", "es"}})
        test.eq(t("Saved."), "Listo.")
        test.eq(t.locale, "es-MX")
    end)

    test("a region's catalog before its language's", function()
        local t = i18n.new({es = ES, ["es-AR"] = {["Saved."] = "Guardado."}}, {locale = "es_AR.UTF-8"})
        test.eq(t("Saved."), "Guardado.")
        test.eq(t("Hello, {name}!", {name = "Ana"}), "Hello, Ana!", "no fallback between catalogs")
        test.eq(t.language, "es-AR")
    end)

    test("the environment's locale by default", function()
        with_env({LANG = "es_ES.UTF-8"}, function()
            test.eq(i18n.new({es = ES})("Saved."), "Listo.")
        end)
        with_env({}, function()
            test.eq(i18n.new({es = ES})("Saved."), "Saved.")
        end)
    end)

    test("a missing entry or value never raises", function()
        local t = i18n.new({es = ES}, {locale = "es"})
        test.eq(t("Not translated, {x}."), "Not translated, {x}.")
        test.eq(t("Hello, {name}!"), "¡Hola, {name}!")
        test.eq(t("Hello, {name}!", {name = 42}), "¡Hola, 42!")
    end)

    test("braces", function()
        local t = i18n.new({}, {locale = "en"})
        test.eq(t("{{literal}} and {x}", {x = "%1"}), "{literal} and %1")
        test.eq(t("a }} b {{"), "a } b {")
        test.eq(t("{not a name!}", {}), "{not a name!}")
        test.eq(t("{x} {y}", {x = "{{y}}", y = "}}"}), "{{y}} }}", "values are never read again")
    end)

    test("plurals", function()
        local t = i18n.new({es = ES}, {locale = "es"})
        test.eq(t.plural("{n} file", "{n} files", 1), "1 archivo")
        test.eq(t.plural("{n} file", "{n} files", 3), "3 archivos")
        test.eq(t.plural("{n} file", "{n} files", 1000000), "1000000 archivos")
        local en = i18n.new({es = ES}, {locale = "en"})
        test.eq(en.plural("{n} file", "{n} files", 1), "1 file")
        test.eq(en.plural("{n} file", "{n} files", 0), "0 files")
        test.eq(en.plural("{n} file", "{n} files", "1.0"), "1.0 files")
        test.eq(en.plural("{n} file in {dir}", "{n} files in {dir}", 2, {dir = "src"}), "2 files in src")
        test.eq(en.plural("{n} file", "{n} files", 2, {n = "two"}), "two files")
    end)

    test("a plural missing a category falls back to other, then to the source", function()
        local ru = i18n.new({ru = {["{n} file"] = {one = "{n} файл", other = "{n} файла"}}}, {locale = "ru"})
        test.eq(ru.plural("{n} file", "{n} files", 1), "1 файл")
        test.eq(ru.plural("{n} file", "{n} files", 5), "5 файла", "many is missing: other")
        local bad = i18n.new({es = {["{n} file"] = "{n} archivo(s)"}}, {locale = "es"})
        test.eq(bad.plural("{n} file", "{n} files", 2), "2 archivo(s)", "a string where a table is due")
        local none = i18n.new({es = {["{n} file"] = {one = "{n} archivo"}}}, {locale = "es"})
        test.eq(none.plural("{n} file", "{n} files", 2), "2 files", "no other: the source")
    end)

    test("a catalog's own plural rule", function()
        local t = i18n.new({xx = {plural = function(n) return n == 2 and "two" or "other" end,
            ["{n} file"] = {two = "a pair", other = "{n} things"}}}, {locale = "xx"})
        test.eq(t.plural("{n} file", "{n} files", 2), "a pair")
        test.eq(t.plural("{n} file", "{n} files", 3), "3 things")
    end)

    test("bad arguments raise", function()
        test.raises(function() i18n.new("es") end, "i18n.new")
        test.raises(function() i18n.new({es = "x"}) end, "i18n.new")
        test.raises(function() i18n.new({}, {locale = 1}) end, "i18n.new")
        test.raises(function() i18n.new({}, {nope = 1}) end, "i18n.new")
        local t = i18n.new({}, {locale = "en"})
        test.raises(function() t(1) end, "t")
        test.raises(function() t("x", "y") end, "t")
        test.raises(function() t.plural("x", nil, 1) end, "t.plural")
    end)
end)

local fs = require("@std.fs")

-- A directory with the given files (name -> text); removed after fn.
local function with_sources(files, fn)
    local dir = assert(fs.temp_dir())
    for name, text in pairs(files) do
        assert(fs.write(dir .. "/" .. name, text, {parents = true}))
    end
    local ok, err = pcall(fn, dir)
    fs.remove(dir, {recursive = true})
    if not ok then error(err, 0) end
end

test.describe("check", function()
    test("good catalogs give no problems", function()
        test.eq(check({es = ES}), {})
        test.eq(check({}), {})
    end)

    test("placeholders that differ", function()
        test.eq(check({es = {["Hello, {name}!"] = "¡Hola, {nombre}!"}}), {
            'es: "Hello, {name}!": placeholders {nombre}, the source has {name}',
        })
        test.eq(check({es = {["{a} {b}"] = "{a}"}}), {
            'es: "{a} {b}": placeholders {a}, the source has {a} {b}',
        })
    end)

    test("plurals: other is required, a category may drop a placeholder", function()
        test.eq(check({es = {["{n} file"] = {one = "un archivo", other = "{n} archivos"}}}), {})
        test.eq(check({es = {["{n} file"] = {one = "{n} archivo"}}}), {
            'es: "{n} file": a plural without other',
        })
        test.eq(check({es = {["{n} file"] = {one = "{n} archivo", other = "{n} {x}"}}}), {
            'es: "{n} file": placeholders {n} {x} in other, the source has {n}',
        })
        test.eq(check({es = {["{n} file"] = {other = "{n} archivos", lots = "x"}}}), {
            'es: "{n} file": lots is no CLDR category',
        })
        test.eq(check({es = {["{n} file"] = 3}}), {
            'es: "{n} file": a string or a table of plural forms expected, got number',
        })
    end)

    test("wider than the source allows, or another number of lines", function()
        -- At most the source's width + 25 % (rounded up), and never less than + 2.
        test.eq(check({es = {["Save the file"] = "Guardar el archivo"}}), {
            'es: "Save the file": line 1 is 18 columns, at most 17 (the source 13)',
        })
        test.eq(check({es = {["Save the file"] = "Guardar archivo"}}), {})
        test.eq(check({es = {["Save the file"] = "Guardar el fichero"}}, {tolerance = 0.5}), {})
        test.eq(check({es = {["Save the file"] = "Guardar archivo"}}, {tolerance = 0}), {
            'es: "Save the file": line 1 is 15 columns, at most 13 (the source 13)',
        })
        test.eq(check({fr = {["No"] = "Non"}, pt = {["{time} left"] = "faltam {time}"}}), {})
        test.eq(check({es = {["Save the file"] = "Guardar"}}), {})
        test.eq(check({es = {["one\ntwo"] = "uno"}}), {
            'es: "one\\ntwo": 1 line(s), the source 2',
        })
        -- Placeholders do not count; wide characters count twice.
        test.eq(check({es = {["{path} saved"] = "{path} listo"}}), {})
        test.eq(check({ja = {["Saved"] = "保存済み"}}), {
            'ja: "Saved": line 1 is 8 columns, at most 7 (the source 5)',
        })
        test.eq(check({es = {["Save the file"] = "Guardar el archivo"}}, {width = false}), {})
    end)

    test("against the source files: missing and extra entries", function()
        with_sources({
            ["main.lua"] = table.concat({
                'local t = require("t")',
                'print(t("Saved."))',
                'print(t "Hello, {name}!")',
                "print(t[[Long\nstring]])",
                'print(t.plural("{n} file", "{n} files", 2))',
                '-- t("in a comment")',
                'print(x.t("a field"), x:t("a method"), "t(\\"in a string\\")")',
                'print(tt("another name"))',
                'print("[" .. t("Concatenated") .. "]", 1 .. t"After a number")',
                'print(t("A long " .. "message", {x = 1}), t("Not " .. constant))',
            }, "\n"),
            ["sub/more.lua"] = 'print(t("Escapes\\t\\"quoted\\" \\65"))',
            ["notes.txt"] = 't("not Lua")',
        }, function(dir)
            local es = {
                ["Saved."] = "Listo.",
                ["{n} file"] = {one = "{n} arch", other = "{n} archs"},
                ["Stale"] = "Viejo",
            }
            test.eq(check({es = es}, {source = dir}), {
                'es: "A long message": missing',
                'es: "After a number": missing',
                'es: "Concatenated": missing',
                'es: "Escapes\\t\\"quoted\\" A": missing',
                'es: "Hello, {name}!": missing',
                'es: "Long\\nstring": missing',
                'es: "Stale": not in the source',
            })
            test.eq(check({es = es}, {source = {dir .. "/main.lua"}, names = {"tt"}}), {
                'es: "Saved.": not in the source',
                'es: "Stale": not in the source',
                'es: "another name": missing',
                'es: "{n} file": not in the source',
            })
        end)
    end)

    test("a plural's width is measured against the source's plural form", function()
        with_sources({["a.lua"] = 'print(t.plural("{n} file", "{n} files", n))'}, function(dir)
            test.eq(check({pt = {["{n} file"] = {one = "{n} arq.", other = "{n} arqs."}}}, {source = dir}), {})
            test.eq(check({pt = {["{n} file"] = {one = "{n} arq.", other = "{n} arquivos"}}}, {source = dir}), {
                'pt: "{n} file": line 1 of other is 9 columns, at most 8 (the source 6)',
            })
            test.eq(check({pt = {["{n} file"] = "{n} arq."}}, {source = dir}), {
                'pt: "{n} file": a plural in the source, a table of forms expected',
            })
        end)
        with_sources({["a.lua"] = 'print(t("Saved."))'}, function(dir)
            test.eq(check({pt = {["Saved."] = {other = "Salvo."}}}, {source = dir}), {
                'pt: "Saved.": not a plural in the source, a string expected',
            })
        end)
    end)

    test("bad arguments raise", function()
        test.raises(function() check("x") end, "i18n.check")
        test.raises(function() check({}, {nope = 1}) end, "i18n.check")
        test.raises(function() check({}, {tolerance = -1}) end, "i18n.check")
        test.raises(function() check({}, {source = "/no/such/dir"}) end, "i18n.check")
    end)
end)

test.describe("found by review", function()
    test("plurals of numbers printed with an exponent, and never a raise in a translator", function()
        test.eq(i18n.plural("en", 1e-7), "other")
        test.eq(i18n.plural("en", 2 ^ 60), "other")
        test.eq(i18n.plural("ru", 1e20), "many")
        local t = i18n.new({}, {locale = "en"})
        test.ok(t.plural("{n} file", "{n} files", 0 / 0):find("nan files$"))
        test.eq(t.plural("{n} file", "{n} files", "not a number"), "not a number files")
    end)

    test("the user's locale: only real tags", function()
        with_env({LANG = "POSIX.UTF-8"}, function() test.eq(i18n.locale(), {}) end)
        with_env({LANG = "c.utf8"}, function() test.eq(i18n.locale(), {}) end)
        with_env({LANG = "en-"}, function() test.eq(i18n.locale(), {}) end)
        with_env({LANG = "english"}, function() test.eq(i18n.locale(), {}) end)
        with_env({LANG = "sr_RS@latin"}, function() test.eq(i18n.locale(), {"sr-Latn-RS", "sr-Latn", "sr"}) end)
        with_env({LANG = "zh_Hant_TW.UTF-8"}, function() test.eq(i18n.locale(), {"zh-Hant-TW", "zh-Hant", "zh"}) end)
    end)

    test("two catalogs for one tag raise", function()
        test.raises(function() i18n.new({es_ES = {}, ["es-ES"] = {}}) end, "i18n.new")
    end)

    test("check: the tolerance in integers; escaped braces measured as shown", function()
        local source = ("x"):rep(30)
        test.eq(check({es = {[source] = ("y"):rep(34)}}, {tolerance = 0.1}), {
            'es: "' .. source .. '": line 1 is 34 columns, at most 33 (the source 30)',
        })
        test.eq(check({es = {["{{name}}"] = "{{nombre_largo}}"}}), {
            'es: "{{name}}": line 1 is 14 columns, at most 8 (the source 6)', -- "{name}" shows 6 columns
        })
    end)

    test("check: {n} is always a plural's placeholder", function()
        test.eq(check({es = {["a file"] = {one = "un archivo", other = "{n} archivos"}}}), {})
    end)

    test("check: Lua 5.1's escapes, CRLF files", function()
        with_sources({["a.lua"] = 'print(t("\\x41"), t("a\\z  b"))\r\nprint(t([[one\r\ntwo]]), t("x\\\r\ny"))\r\n'},
            function(dir)
                test.eq(check({es = {}}, {source = dir}), {
                    'es: "az  b": missing', 'es: "one\\ntwo": missing', 'es: "x\\ny": missing', 'es: "x41": missing',
                })
            end)
    end)

    test("check: a source that cannot be read is a problem; links are followed", function()
        with_sources({["real.lua"] = 'print(t("linked"))', ["bad.lua"] = 'print(t("x"))'}, function(dir)
            assert(fs.mkdir(dir .. "/sub"))
            assert(fs.symlink(dir .. "/real.lua", dir .. "/sub/link.lua"))
            assert(fs.chmod(dir .. "/bad.lua", tonumber("000", 8)))
            local problems = check({es = {linked = "enlazado"}}, {source = dir .. "/sub"})
            test.eq(problems, {})
            problems = check({es = {linked = "enlazado", x = "x"}}, {source = dir})
            assert(fs.chmod(dir .. "/bad.lua", tonumber("644", 8)))
            -- root reads anything: the case only holds for other users.
            if #problems > 0 then
                local text = table.concat(problems, "\n")
                test.ok(text:find('source: "' .. dir .. '/bad.lua": cannot read', 1, true), text)
            end
        end)
    end)

    test("check: options are checked", function()
        test.raises(function() check({}, {width = "no"}) end, "width")
        test.raises(function() check({}, {names = "t"}) end, "names")
        test.raises(function() check({}, {source = 3}) end, "source")
    end)
end)
