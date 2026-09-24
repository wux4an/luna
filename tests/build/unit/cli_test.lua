-- luna.build.cli: arguments of `luna build`.
local cli = require("luna.build.cli")
local test = require("@std.test")

test("only the input uses the defaults", function()
    local options = assert(cli.parse({"app.lua"}))
    assert(options.entry == "app.lua")
    assert(options.output == nil)
    assert(options.target == nil)
    assert(options.optimize == "speed", options.optimize)
    assert(options.verbose == false)
end)

test("short options with a separate value", function()
    local options = assert(cli.parse({"-o", "out", "-t", "linux/arm64", "-O", "size", "-v", "app.lua"}))
    assert(options.output == "out" and options.target == "linux/arm64")
    assert(options.optimize == "size" and options.verbose == true)
end)

test("long options with = and separate", function()
    local options = assert(cli.parse({"app.lua", "--output=out", "--target", "arm64", "--optimize=debug", "--verbose"}))
    assert(options.output == "out" and options.target == "arm64")
    assert(options.optimize == "debug" and options.verbose == true)
end)

test("--help requires no input", function()
    local options = assert(cli.parse({"--help"}))
    assert(options.help == true)
end)

test("no input is an error", function()
    local options, err = cli.parse({"-O", "size"})
    assert(options == nil and err:find("missing input file"), err)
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
