-- @std.sqlite (docs/specs/std-sqlite.md): SQLite's amalgamation behind a
-- synchronous driver: values, rows, transactions, functions, backup and
-- the untrusted mode, on temporary files and :memory:.
local sqlite = require("@std.sqlite")
local test = require("@std.test")

test.describe("build", function()
    test("SQLite 3.54.0", function()
        test.eq(sqlite.version(), "3.54.0")
    end)
end)
