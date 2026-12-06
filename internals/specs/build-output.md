# Spec: `luna build`'s output

Status: **draft** (2026-12-06), chosen by the user from previews (luna build output artifact). Roadmap: 6.4
(output polish), read.txt points 4 and 4.1. Implemented after `luna graph`.

## Progress: "Phases"

While building, on a terminal, one live line at the bottom:

```
☾ luna build  orbit 0.3.0 · speed · 3 targets
  ✓ resolve     14 modules · 3 of @std
  ✓ build.lua   2 modules generated
  ✓ compile     @std.json ◆

  ◑ ━━━━━━━━━━━━╸─────────── 50%  compile @std.http.client ◆
```

- **The moon:** it fills with the progress (○ ◔ ◑ ◕ ●).
- **The bar:** `━` for what is done, `╸` for the edge, `─` for what is left.
- **The live line:** the percentage, then the step that is running and what it works on.
- **Finished steps:** they stay above, each with `✓`, its name and a dim detail.
- **The steps:** what the build really does. Resolve, build.lua, the native objects and the runtime
  per target, then the link per target. The percentage weights them by their usual cost, which the
  build cache keeps.
- **Off a terminal (a pipe, CI, `NO_COLOR`):** no live line and no colours. Finished steps print as
  plain lines.
- `-q` prints nothing but errors.

## The summary

The user does not want the "orbit is in orbit" flourish. The end is a plain summary in the same style:

```
  ● built orbit 0.3.0 in 2.6 s
    dist/orbit-linux-amd64   262 KB
    dist/orbit-linux-arm64   258 KB
    dist/orbit-linux-rv64    271 KB
```

## 4.1: the final message from `build.lua`: `build.summary{…}`

A build script says what it made, and luna writes the line in its style and language:

```lua
build.summary{
  made = "site", count = #pages, unit = "pages",
  into = "dist", link = "dist/index.html",
  message = "{made} ready: {count} {unit} in {into}",   -- optional: the whole line, with the same fields
}
```

- The user's notes: the final message can be customised, and it supports @std.color (colours and
  styles).
- **Values:**
  - fields may be strings, or text painted with @std.color/@std.tty (`tty.style`);
  - `message` is a template over the fields, so a project can replace luna's sentence;
  - off a terminal, colours are stripped.
- **Default:** without `build.summary`, a build that only installs files says so, as today, but in the
  new summary's style.
- **Where:** `build.summary` lives in @std.build (only in build.lua), with annotations, an example, and
  the sandbox's rules: it is data, so it needs no permission.
