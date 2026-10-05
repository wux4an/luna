# Spec: `@std.log`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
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
