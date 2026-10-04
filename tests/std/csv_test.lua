-- @std.csv (docs/specs/std-csv.md): RFC 4180 and common dialects, records,
-- streaming, errors with positions, and the csv-spectrum cases (fetched
-- into build/testdata/ through scripts/deps.lock; tests run from the
-- repository root).
local csv = require("@std.csv")
local fs = require("@std.fs")
local json = require("@std.json")
local test = require("@std.test")

local SPECTRUM = "build/testdata/csv-spectrum"

local function invalid(fragment, ...)
    local v, message, code = ...
    test.eq({v, code}, {nil, "invalid"})
    test.ok(message:find(fragment, 1, true), message)
end

test.describe("decode", function()
    test("RFC 4180", function()
        test.eq(assert(csv.decode('name,age\r\n"Doe, J.",42\r\n')), {{"name", "age"}, {"Doe, J.", "42"}})
        test.eq(assert(csv.decode('a,"b ""q"" c","multi\nline"\n')), {{"a", 'b "q" c', "multi\nline"}})
        test.eq(assert(csv.decode("a,b\n1,2")), {{"a", "b"}, {"1", "2"}}, "no final line break")
        test.eq(assert(csv.decode("a,,c\n,\n")), {{"a", "", "c"}, {"", ""}})
        test.eq(assert(csv.decode('""\n')), {{""}})
        test.eq(assert(csv.decode("a\r1\r")), {{"a"}, {"1"}}, "CR alone ends a record")
        test.eq(assert(csv.decode("a\n\n1\n")), {{"a"}, {"1"}}, "empty lines are skipped")
        test.eq(assert(csv.decode("")), {})
    end)

    test("dialects and BOM", function()
        test.eq(assert(csv.decode("a;b\n1;2\n", {delimiter = ";"})), {{"a", "b"}, {"1", "2"}})
        test.eq(assert(csv.decode("a\tb\n", {delimiter = "\t"})), {{"a", "b"}})
        test.eq(assert(csv.decode("a,'b,c'\n", {quote = "'"})), {{"a", "b,c"}})
        test.eq(assert(csv.decode("\239\187\191a,b\n")), {{"a", "b"}})
    end)

    test("records", function()
        test.eq(assert(csv.decode("name,age\nann,7\nbob,9\n", {header = true})), {{name = "ann", age = "7"},
            {name = "bob", age = "9"}})
        test.eq(assert(csv.decode("ann,7\n", {header = {"name", "age"}})), {{name = "ann", age = "7"}})
        test.eq(assert(csv.decode("a,b\n1\n1,2,3\n", {header = true})), {{a = "1"}, {a = "1", b = "2", [3] = "3"}},
            "missing fields are nil, extra fields keep their position")
        invalid("line 2: 1 field(s), expected 2", csv.decode("a,b\n1\n", {header = true, strict = true}))
    end)

    test("errors with line and column", function()
        invalid("line 2, column 3: unterminated quoted field", csv.decode('a\nb,"c\n'))
        invalid("line 1, column 2: quote in an unquoted field", csv.decode('a"b\n'))
        invalid("line 1, column 4: text after a closing quote", csv.decode('"a"b,c\n'))
    end)

    test("csv-spectrum", function()
        local names = assert(fs.list(SPECTRUM .. "/csvs"), "csv-spectrum missing: build with xmake, run from the root")
        test.ok(#names >= 11)
        for _, name in ipairs(names) do
            local base = name:match("^(.*)%.csv$")
            local expected = assert(json.decode(assert(fs.read(SPECTRUM .. "/json/" .. base .. ".json"))))
            local got = assert(csv.decode(assert(fs.read(SPECTRUM .. "/csvs/" .. name)), {header = true}))
            test.eq(got, expected, name)
        end
    end)
end)

test.describe("streaming", function()
    test("rows from a file, across chunk boundaries", function()
        local dir = assert(fs.temp_dir())
        local path = dir .. "/big.csv"
        local f = assert(fs.open(path, "w"))
        local w = csv.writer(f, {header = {"id", "text"}})
        local long = ('x"y,z\n'):rep(3000)
        for i = 1, 300 do assert(w:write({id = tostring(i), text = i % 7 == 0 and long or "plain"})) end
        f:close()
        local n = 0
        local source = assert(fs.open(path))
        for record, err in csv.rows(source, {header = true}) do
            test.ok(record, err)
            n = n + 1
            test.eq(record.id, tostring(n))
            test.eq(record.text, n % 7 == 0 and long or "plain")
        end
        source:close()
        test.eq(n, 300)
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("rows from a string; errors are items", function()
        local got = {}
        for row in csv.rows("a,b\n1,2\n") do got[#got + 1] = row end
        test.eq(got, {{"a", "b"}, {"1", "2"}})
        local items = {}
        for row, err in csv.rows('a\n"open\n') do items[#items + 1] = row or err end
        test.eq(items[1], {"a"})
        test.ok(type(items[2]) == "string" and items[2]:find("unterminated", 1, true), tostring(items[2]))
        test.eq(#items, 2)
    end)
end)

test.describe("encode", function()
    test("quotes only when needed; CRLF by default", function()
        test.eq(csv.encode({{"a", "b,c"}, {"1", 'say "hi"'}, {" x", "y\nz"}}),
            'a,"b,c"\r\n1,"say ""hi"""\r\n" x","y\nz"\r\n')
        test.eq(csv.encode({{"a", "b"}}, {crlf = false, delimiter = ";"}), "a;b\n")
        test.eq(csv.encode({{name = "ann", age = 7}}, {header = {"name", "age"}}), "name,age\r\nann,7\r\n")
        test.eq(csv.encode({{"x"}}, {bom = true}), "\239\187\191x\r\n")
        test.eq(csv.encode({}), "")
    end)

    test("random round trips", function()
        math.randomseed(3)
        local alphabet = {"a", "b", ",", '"', "\n", "\r", " ", "é", ";"}
        for _ = 1, 300 do
            local rows = {}
            for r = 1, math.random(1, 5) do
                local row = {}
                for c = 1, math.random(1, 4) do
                    local field = {}
                    for k = 1, math.random(0, 6) do field[k] = alphabet[math.random(#alphabet)] end
                    row[c] = table.concat(field)
                end
                if #row == 1 and row[1] == "" then row[1] = "x" end -- a lone empty field is an empty line
                rows[r] = row
            end
            test.eq(assert(csv.decode(csv.encode(rows))), rows)
        end
    end)

    test("arguments and the alias", function()
        test.raises(function() csv.decode(1) end, "string expected")
        test.raises(function() csv.decode("a", {delimiter = ",,"}) end, "one byte")
        test.ok(require("std.csv") == csv)
    end)
end)
