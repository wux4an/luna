# Spec: `luna build`'s output

Status: **done** (2026-12-06), chosen by the user from previews (luna build output artifact). Roadmap: 6.4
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

## Decisions taken while implementing

1. **Modules.** `luna.cmd.build.progress` holds the frames as pure functions (`moon`, `bar`, `fraction`,
   `live_line`, `step_line`, `header`, `closing`, `files`) and the reporter, which only decides what to write
   and when; `luna.cmd.build.summary` checks and writes `build.summary`. Both are unit tested without a
   terminal (tests/build/unit/progress_test.lua, summary_test.lua).
2. **When the live line is drawn:** stdout is a terminal, its color depth is not 0 (so never with `NO_COLOR`,
   `TERM=dumb` or a pipe, even with `FORCE_COLOR`) and the build is not `-v`. Otherwise the steps are plain
   lines, with the same glyphs and no escape sequences. A reporter wipes its line (`\r ESC[2K`) before
   anything else is printed: `ui.fail` and `ui.warn` do it through `progress.interrupt()`, build.lua's own
   output and the link do it with `suspend()`.
3. **The steps** are `build.lua` (only with a script), then `resolve`, `compile` and `link` for each target (the
   target's label follows the name with several). `compile` is the runtime, each native @std module and each
   native module of build.lua: those are its units, so the bar moves inside the step. A step that has a detail
   writes it in dim after a column of the longest name.
4. **Weights.** A step's weight is what its kind cost the last time, in seconds
   (`<cache>/build-costs.lua`, the longest step of the kind, averaged with the old value, never below 0.05 s);
   without a file, a guess (script 3, resolve 0.5, compile 8, link 1.5). The file is not part of any binary.
5. **The summary** is `● built <name> in <s> s` and a line for each binary (path, size). The name is the
   package's name and version in a project, the output's name for a file. Off a terminal it is the same text
   without color. `-q` hides everything but errors and warnings.
6. **`build.summary`** is checked in the script's process (`luna.cmd.build.summary.check`: `made` needed, text
   fields, `count` a whole number, `message` naming only fields, one call) and kept in `results.lua` as
   `summary`, so a rerun that reuses the results says it too. The driver writes it after the binaries (and
   instead of the install line of a build with no Lua program), once for the same text.
7. **Text from a script reaches a terminal clean.** Only color sequences (`ESC [ … m`) survive, and only on a
   terminal; every other control character, C1 controls and any other escape (a title, a clipboard write) is
   dropped, and a color left open is closed. A script cannot ask the terminal for its depth, and
   `@std.tty` is not in the sandbox: `@std.color` is (it is pure), and `color.paint(text, spec, depth)` takes
   the depth as an argument.
8. **Default for an install-only build:** the old sentence, in the summary's style: `● installed 3 files in
   dist (linux/amd64, speed)`.

## Decisions from the adversarial review (2026-12-06)

9. **Bundles first.** Every target's bundle (`runtime.bundle`: its `luna.cfg`) is checked before the build
   writes or compiles anything; a missing one is E0402 and leaves no half of a `dist`.
10. **Cleaning a script's text** (`summary.clean`) drops whole sequences: CSI, OSC, DCS, SOS, PM and APC with their
    bodies (up to BEL or ST, or the end), other escapes with their intermediates, a raw 0x9B or any byte that
    is not UTF-8, C1 controls, bidirectional overrides, embeddings and isolates (U+202A-202E, U+2066-2069,
    marks U+200E/F, U+061C), zero-width and formatting characters (U+200B-200D, U+2060-2064, U+FEFF, U+00AD, U+180E),
    and turns line and paragraph separators into spaces. Only SGR colors survive, and only on a terminal.
11. **Step names are translated** (`resolve`, `compile`, `link`, `compile runtime`, `compile {module} ◆`; `build.lua` is
    a file name and stays). The ids and the weights go by kind.
12. **Numbers.** A count prints as digits (`%.0f`: 2^53 is `9007199254740992`, never `9.0e+15`); it must be a whole number
    from 0 to 2^53, and the messages say which field is wrong and how (`count must be a whole number`, `unit
    must be text`, `made must not be empty`, `x is not a field`).
13. **The live line is closed** by an uncaught error (the build runs under `xpcall`; `progress.abort()` wipes the line and
    starts another before the message and the traceback), by SIGINT, SIGTERM and SIGHUP (`Reporter:guard`, @std.signal:
    wipe, new line, then the signal takes its course) and by `ui.fail` and `ui.warn` (`progress.interrupt()`).
    The handlers are put back when the reporter closes (`luna run` builds and then runs the program).
    Tested on a pseudo-terminal with Ctrl-C (tests/build/script/output_pty_test.lua).
14. **The costs file is data.** `<cache>/build-costs.lua` is read by `progress.decode_costs` (a strict pattern of
    `["kind"]=seconds,` entries, at most 4 KiB, never run) and a number counts only when it is finite and in (0, 3600];
    anything else is the guess. A `build.lua` step's default weight is 3.
15. **Narrow terminals.** Below 20 columns (or an unknown width) there is no live line, only plain steps; above, the line
    keeps the bar and the label inside `width - 1` columns, dropping the label before it wraps.
