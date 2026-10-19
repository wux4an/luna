# Spec: `@std.log`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-log`).

## Objective

Structured logging for programs and services: levels, fields that stay
fields (not interpolated into text), human-readable text on a terminal
and JSON for machines, per-module loggers, configured from the
environment.

## API

```lua
local log = require("@std.log")

log.info("server started", {port = 8080})
local db = log.named("db", {pool = "main"})
db.debug("query", {sql = sql, ms = 12})
log.configure({level = "debug", format = "json", modules = {db = "warn"}})
```

Output, text (on a terminal, with colors):

```
2026-10-05T14:03:05.120Z INFO  server started port=8080
2026-10-05T14:03:05.131Z DEBUG db: query pool=main sql="select 1" ms=12
```

JSON: `{"time":"…","level":"info","msg":"server started","port":8080}`.

| Function | Result |
|---|---|
| `log.trace/debug/info/warn/error(msg, fields?)` | Log through the default logger |
| `log.named(name, fields?)` | A logger with a name and fields added to each line |
| `logger:with(fields)` | A child logger with more fields |
| `log.configure(opts)` | `level`, `format` (`"text"`, `"json"`), `output` (an `@std.fs` file, default stderr), `color` (`"auto"`, `true`, `false`), `modules` (level per logger name), `time` (`"utc"`, `"local"`, `false`) |
| `log.enabled(level, name?)` | To skip expensive fields |
| `log.with(fields)` | A logger without a name and with fields |

## Behavior

- The default level is `info`; `LUNA_LOG` sets level and modules
  (`LUNA_LOG=debug,db=warn`), `LUNA_LOG_FORMAT=json` the format.
- Each record is written as one line with one write call (lines of
  concurrent processes do not interleave).
- Field values go through `fmt.inspect` (text) or `json.encode` (JSON);
  a field that cannot be encoded is written as its `tostring`, never an
  error from a log call.
- Colors follow `@std.tty`'s policy.

## Technical design

Pure Lua over `@std.tty`, `@std.time`, `@std.json` and `@std.fmt`.

## Testing strategy

`tests/std/log_test.lua`: levels and filtering per module, both formats
(exact lines with a fixed clock), fields from loggers and calls, the
environment variables, values that cannot be encoded, colors on and off.
Runs as a binary.

## Success criteria

1. JSON output is valid JSON Lines that `json.lines` reads back.

## Decisions

1. Fields stay structured (as Go's slog), messages are constant strings.

### Taken during implementation

2. **The environment wins over `configure`**: `LUNA_LOG` and
   `LUNA_LOG_FORMAT` are what the person running the program uses to
   see more, so code cannot override them. An invalid entry is reported
   once, as a warning from the logger `log`, and ignored.
3. **A name's level applies to the names under it** (`db` to
   `db.pool`), the nearest one winning; `off` is a level.
4. **Field order is fixed**: the logger's fields (sorted), then the
   call's (sorted); a field given again in the call replaces the
   logger's. JSON keys start with `time`, `level`, `logger`, `msg`.
5. **Text values are plain when they read unambiguously** (letters,
   digits, `._/:@+-`) and quoted otherwise; tables go through
   `fmt.inspect` on one line.
6. `clock` (an option) gives the time, for exact tests.
7. NaN and infinities are written `nan`, `inf`, `-inf` in text (the C
   library's spelling varies); JSON writes what it cannot encode as its
   `tostring`.
