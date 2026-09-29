-- The files of a new project (docs/specs/luna-init.md). `name` is already
-- validated ([a-z][a-z0-9_-]*), so it is safe inside TOML and Lua strings.
local templates = {}

-- name -> {{path, content}, ...} in creation order
function templates.files(name)
    return {
        {"Luna.toml", ([[
[package]
name = "%s"
version = "0.1.0"

# Defaults; uncomment to change them.
# [build]
# entry = "src/main.lua"
# output = "dist"
# optimize = "speed"          # speed | size | debug
# targets = []                # e.g. ["linux/amd64", "linux/arm64"]; empty = this machine
#
# [test]
# paths = ["tests", "src"]
# timeout = 60                # seconds per file; 0 = none
# jobs = 0                    # files in parallel; 0 = the number of cores
]]):format(name)},
        {"README.md", ([[
# %s

A Luna project.

- `luna run` runs `src/main.lua` (`luna run -- <args>` passes arguments).
- `luna test` runs the tests in `tests/` and `src/`.
- `luna build` builds a static binary: `dist/%s`.
]]):format(name, name)},
        {".gitignore", "dist/\n"},
        {".luarc.json", [[
{
  "runtime.version": "Lua 5.1",
  "workspace.ignoreDir": ["dist"]
}
]]},
        {"src/main.lua", [[
-- Entry point: `luna run` runs it and `luna build` turns it into a binary.
local greet = require("greet")

print(greet.hello(arg[1] or "world"))
]]},
        {"src/greet.lua", [[
local greet = {}

--- A greeting for `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
    return ("Hello, %s!"):format(name)
end

return greet
]]},
        {"tests/greet_test.lua", [[
local greet = require("greet")
local test = require("@std.test")

test("greets by name", function()
    test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
]]},
    }
end

-- The files `git init` writes for an empty repository (git never runs).
templates.git = {
    dirs = {".git/objects/info", ".git/objects/pack", ".git/refs/heads", ".git/refs/tags", ".git/info"},
    files = {
        {".git/HEAD", "ref: refs/heads/main\n"},
        {".git/config", [[
[core]
	repositoryformatversion = 0
	filemode = true
	bare = false
	logallrefupdates = true
]]},
        {".git/description", "Unnamed repository; edit this file 'description' to name the repository.\n"},
        {".git/info/exclude", [[
# git ls-files --others --exclude-from=.git/info/exclude
# Lines that start with '#' are comments.
# For a project mostly in C, the following would be a good set of
# exclude patterns (uncomment them if you want to use them):
# *.[oa]
# *~
]]},
    },
}

return templates
