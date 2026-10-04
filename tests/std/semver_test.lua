-- @std.semver (docs/specs/std-semver.md): SemVer 2.0.0 and node-semver's
-- ranges (cases adapted from node-semver: semver_cases.lua).
local semver = require("@std.semver")
local test = require("@std.test")
local cases = require("semver_cases")

test.describe("versions", function()
    test("parse", function()
        local v = assert(semver.parse("1.4.0-beta.2+build.7"))
        test.eq({v.major, v.minor, v.patch}, {1, 4, 0})
        test.eq(v.prerelease, {"beta", 2})
        test.eq(v.build, {"build", "7"})
        test.eq(tostring(v), "1.4.0-beta.2+build.7")
        test.eq(tostring(assert(semver.parse(" v1.2.3 ", {loose = true}))), "1.2.3")
        test.eq(tostring(assert(semver.parse("=1.2.3", {loose = true}))), "1.2.3")
    end)

    test("valid and invalid (SemVer 2.0.0's grammar)", function()
        for _, s in ipairs({"0.0.4", "1.2.3", "10.20.30", "1.1.2-prerelease+meta", "1.1.2+meta", "1.1.2+meta-valid",
            "1.0.0-alpha", "1.0.0-beta", "1.0.0-alpha.beta", "1.0.0-alpha.beta.1", "1.0.0-alpha.1", "1.0.0-alpha0.valid",
            "1.0.0-alpha.0valid", "1.0.0-rc.1+build.1", "2.0.0-rc.1+build.123", "1.2.3-beta", "10.2.3-DEV-SNAPSHOT",
            "1.2.3-SNAPSHOT-123", "2.0.0+build.1848", "2.0.1-alpha.1227", "1.0.0-alpha+beta",
            "1.2.3----RC-SNAPSHOT.12.9.1--.12+788", "1.2.3----R-S.12.9.1--.12+meta", "1.0.0+0.build.1-rc.10000aaa-kk-0.1",
            "1.0.0-0A.is.legal"}) do
            test.eq(semver.valid(s), true, s)
        end
        for _, s in ipairs({"1", "1.2", "1.2.3-0123", "1.2.3-0123.0123", "1.1.2+.123", "+invalid", "-invalid",
            "-invalid+invalid", "alpha", "alpha.beta.1", "01.1.1", "1.01.1", "1.1.01", "1.2.3.DEV", "1.2-SNAPSHOT",
            "1.2.31.2.3----RC-SNAPSHOT.12.09.1--..12+788", "+justmeta", "9.8.7+meta+meta", "9.8.7-whatever+meta+meta",
            "v1.2.3", " 1.2.3", "99999999999999999.0.0"}) do
            test.eq(semver.valid(s), false, s)
            local v, _, code = semver.parse(s)
            test.eq({v, code}, {nil, "invalid"}, s)
        end
    end)

    test("precedence (SemVer 2.0.0 §11)", function()
        local chain = {"1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2",
            "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0", "2.0.0", "2.1.0", "2.1.1"}
        for i = 1, #chain - 1 do
            test.eq(semver.compare(chain[i], chain[i + 1]), -1, chain[i] .. " < " .. chain[i + 1])
            test.eq(semver.compare(chain[i + 1], chain[i]), 1)
        end
        test.eq(semver.compare("1.0.0+a", "1.0.0+b"), 0, "build metadata is ignored")
        for _, c in ipairs(cases.comparisons) do
            test.eq(semver.compare(c[1], c[2]), 1, c[1] .. " > " .. c[2])
        end
        local a, b = assert(semver.parse("1.2.3")), assert(semver.parse("1.10.0"))
        test.ok(a < b and a <= b and not (a == b) and a == assert(semver.parse("1.2.3+x")))
        test.eq(semver.sort({"1.10.0", "1.2.3", "1.2.3-rc.1"}), {"1.2.3-rc.1", "1.2.3", "1.10.0"})
        test.eq(semver.sort({"1.10.0", "1.2.3"}, {descending = true}), {"1.10.0", "1.2.3"})
    end)

    test("increments (node-semver's cases)", function()
        for _, c in ipairs(cases.increments) do
            test.eq(semver.increment(c[1], c[2], c[4]), c[3], table.concat(c, " "))
        end
        local v, _, code = semver.increment("fake", "major")
        test.eq({v, code}, {nil, "invalid"})
        test.raises(function() semver.increment("1.2.3", "fake") end, "part")
        test.raises(function() semver.increment("1.2.0", "prerelease", "invalid/preid") end, "identifier")
    end)
end)

test.describe("ranges", function()
    test("node-semver's range-include cases", function()
        for _, c in ipairs(cases.range_include) do
            test.eq(semver.satisfies(c[2], c[1], {include_prerelease = c[3]}), true, ("%q includes %q"):format(c[1], c[2]))
        end
    end)

    test("node-semver's range-exclude cases", function()
        for _, c in ipairs(cases.range_exclude) do
            test.ok(not semver.satisfies(c[2], c[1], {include_prerelease = c[3]}), ("%q excludes %q"):format(c[1], c[2]))
        end
    end)

    test("max and min satisfying; parsed ranges", function()
        test.eq(semver.max_satisfying({"1.2.0", "1.9.3", "2.0.0"}, "~1.2 || ^1.9"), "1.9.3")
        test.eq(semver.min_satisfying({"1.2.0", "1.9.3", "2.0.0"}, ">=1.5"), "1.9.3")
        test.eq(semver.max_satisfying({"1.0.0", "garbage"}, "^2"), nil)
        local r = assert(semver.range("^1.2.0"))
        test.eq({r:test("1.9.9"), r:test("2.0.0")}, {true, false})
        local v, _, code = semver.range(">=x.1.0 <<1")
        test.eq({v, code}, {nil, "invalid"})
    end)

    test("arguments and the alias", function()
        test.raises(function() semver.parse(1) end, "string expected")
        test.ok(require("std.semver") == semver)
    end)
end)
