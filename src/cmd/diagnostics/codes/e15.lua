-- E15xx: `luna graph`, the module viewer (internals/specs/luna-graph.md).
return {
  {
    code = "E1501",
    name = "graph-no-entry",
    summary = "this project has no Lua entry: pass a file to luna graph",
    explain = [===[
`luna graph` without a file draws the project's entry and what it requires. A project with
`[build] entry = false` has no Lua program (only a build script), so there is nothing to start from.

```lua
-- shell: luna graph        (in a project whose Luna.toml has `entry = false`)
```

Pass the file to start from: `luna graph src/app.lua`.
]===],
  },
  {
    code = "E1502",
    name = "graph-image-to-terminal",
    summary = "an image cannot be written to a terminal: use -o or redirect the output",
    explain = [===[
`--format svg` and `--format treemap` make images, which a terminal cannot show. luna refuses to fill
the screen with markup.

```lua
-- shell: luna graph --format svg
```

Write it to a file, `luna graph --format svg -o modules.svg`, or pipe it: `luna graph --format svg > modules.svg`.
]===],
  },
  {
    code = "E1503",
    name = "graph-unknown-module",
    summary = "--focus names a module that is not in the program's graph",
    explain = [===[
`--focus <module>` keeps what a module depends on and what uses it. The name must be one of the graph's
nodes: a module as it is required (`greet`), the entry's file, or an @std module (`@std.json`). Without
`--std`, an @std module's internal parts and native cores are not nodes.

```lua
-- shell: luna graph --focus nothing
```

List the names with `luna graph`; add `--std` to see @std's parts.
]===],
  },
  {
    code = "E1504",
    name = "graph-no-project",
    summary = "--deps needs a project: there is no Luna.toml here or above",
    explain = [===[
`luna graph --deps` shows the packages of the project's `Luna.lock`. Outside a project there is no lock.

```lua
-- shell: cd /tmp && luna graph --deps
```

Run it inside a project (`luna init` makes one), or draw the modules of a file without `--deps`.
]===],
  },
  {
    code = "E1505",
    name = "graph-write-failed",
    summary = "the output file of luna graph could not be written",
    explain = [===[
`-o <file>` writes the graph to a file. The system refused: the directory does not exist or cannot be
written.

```lua
-- shell: luna graph -o /proc/nothing/graph.txt
```

Check the path and its permissions.
]===],
  },
}
