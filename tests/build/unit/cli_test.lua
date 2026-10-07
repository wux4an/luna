-- luna.cmd.build.cli: arguments of `luna build`.
local cli = require("luna.cmd.build.cli")
local test = require("@std.test")

test("only the input: nothing else set (defaults depend on the mode)", function()
    local options = assert(cli.parse({"app.lua"}))
    test.eq(options, {entry = "app.lua", targets = {}, verbose = false, quiet = false, help = false})
end)

test("short options with a separate value", function()
    local options = assert(cli.parse({"-o", "out", "-t", "linux/arm64", "-O", "size", "-v", "-q", "app.lua"}))
    assert(options.output == "out")
    test.eq(options.targets, {"linux/arm64"})
    assert(options.optimize == "size" and options.verbose == true and options.quiet == true)
end)

test("long options with = and separate", function()
    local options = assert(cli.parse({"app.lua", "--output=out", "--target", "arm64", "--optimize=debug", "--verbose",
        "--quiet"}))
    assert(options.output == "out")
    test.eq(options.targets, {"arm64"})
    assert(options.optimize == "debug" and options.verbose == true and options.quiet == true)
end)

test("--target can be repeated", function()
    local options = assert(cli.parse({"-t", "linux/amd64", "--target=linux/arm64", "--target", "rv64"}))
    test.eq(options.targets, {"linux/amd64", "linux/arm64", "rv64"})
end)

test("--help requires no input", function()
    local options = assert(cli.parse({"--help"}))
    assert(options.help == true)
end)

test("no input: project mode (the entry comes from Luna.toml)", function()
    local options = assert(cli.parse({"-O", "size"}))
    test.eq(options.entry, nil)
end)

test("two inputs is an error", function()
    local options, err = cli.parse({"a.lua", "b.lua"})
    assert(options == nil and err:find("b.lua"), err)
end)

test("unknown option is an error", function()
    local options, err = cli.parse({"app.lua", "--nope"})
    assert(options == nil and err:find("%-%-nope"), err)
end)

test("option without a value is an error", function()
    local options, err = cli.parse({"app.lua", "-o"})
    assert(options == nil and err:find("%-o"), err)
end)

test("invalid optimization mode is an error", function()
    local options, err = cli.parse({"app.lua", "-O", "fast"})
    assert(options == nil and err:find("fast") and err:find("speed"), err)
end)
