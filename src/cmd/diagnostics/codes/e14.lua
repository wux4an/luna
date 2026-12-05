-- E14xx: `luna bridge`, symbiosis with engines that embed Lua (internals/specs/luna-bridge.md).
return {
  {
    code = "E1401",
    name = "bridge-no-project",
    summary = "luna bridge needs a project: there is no Luna.toml here or above",
    explain = [===[
The bridge's host serves one project: the directory with the `Luna.toml` that `luna bridge init` writes (a
`[bridge]` table holds its luna-side modules). The command found no `Luna.toml` in the current directory or
above it.

```lua
-- shell: cd /tmp && luna bridge serve
```

Run `luna bridge init` in the engine's project first, or `cd` into it.
]===],
  },
  {
    code = "E1402",
    name = "bridge-host-failed",
    summary = "the bridge's host did not start",
    explain = [===[
`luna bridge serve --detach` starts the host in the background and waits for it to serve the project. It did
not: the host's log, in its directory under `$XDG_RUNTIME_DIR` (or luna's cache, `run/`), says why.

```lua
-- shell: luna bridge serve --detach   (in a directory that cannot be written)
```

Run `luna bridge serve` in the foreground to see the problem.
]===],
  },
  {
    code = "E1403",
    name = "bridge-write-failed",
    summary = "a file of the bridge could not be written",
    explain = [===[
`luna bridge init` and `luna bridge bundle` write files (the SDK, `Luna.toml`, the binary). The
system refused one of them.

```lua
-- shell: luna bridge init /proc/nothing
```

Check that the directory exists and can be written.
]===],
  },
  {
    code = "E1404",
    name = "bridge-bundle-failed",
    summary = "luna bridge bundle could not build the host's binary",
    explain = [===[
`luna bridge bundle` builds the host with `luna build`, holding the @std modules the engine's scripts use and
the luna-side modules. The build failed; its message comes before this one.

```lua
-- shell: luna bridge bundle -t windows/amd64
```

Fix the problem the build names (a luna-side module that does not compile, an unsupported target).
]===],
  },
}
