-- E11xx: build.lua (internals/specs/build-script.md).
return {
  {
    code = "E1101",
    name = "build-script-failed",
    summary = "build.lua stopped with an error",
    explain = [===[
`luna build`, `luna run` and `luna test` run the project's `build.lua`
before they build. The script ran, and it stopped: it raised an error,
called `build.fail`, or its process ended before it finished (for
example, it was killed). The message names the script's file and line.

```lua
-- build.lua
local build = require("@std.build")
error("the data directory is missing")
```

Fix what the message says, then run the command again. A script that
needs a file checks for it, and says what to do:

```lua
-- build.lua
local build = require("@std.build")
local fs = require("@std.fs")
if not fs.is_dir("data") then
  error("create the data directory first: mkdir data")
end
```
]===],
  },
  {
    code = "E1105",
    name = "build-script-missing",
    summary = "`[build] script` names a file that does not exist",
    explain = [===[
`[build] script` of `Luna.toml` gives the build script's path, relative
to the project's root. Without it, `build.lua` is used when it exists.
A script that is named and missing is an error, not a project without
a script.

```lua
-- Luna.toml
-- [build]
-- script = "tools/build.lua"   (there is no tools/build.lua)
```

Create the file, correct the path, or write `script = false` to run no
script.

```lua
-- Luna.toml
-- [build]
-- script = false
```
]===],
  },
  {
    code = "W1101",
    name = "build-script-warning",
    summary = "build.lua reported a problem and went on",
    explain = [===[
The script called `build.warn(message)`. The build goes on; the message
shows where the script said it.

```lua
-- build.lua
local build = require("@std.build")
build.warn("the table is empty")
```

Fix what the message says, or remove the call if it is not a problem.
]===],
  },
}
