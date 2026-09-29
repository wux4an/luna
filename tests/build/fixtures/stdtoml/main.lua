-- @std.toml in a binary.
local toml = require("@std.toml")
local config = assert(toml.decode('[package]\nname = "hello"\nversion = "0.1.0"\n[build]\ntargets = ["linux/amd64", "linux/arm64"]\n'))
print(config.package.name, config.package.version, #config.build.targets, config.build.targets[2])
print(select(2, toml.decode("a = \n")))
