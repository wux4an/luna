---
title: Safe defaults
order: 70
---

# Safe defaults

The standard library chooses the safe behavior when you do not say otherwise. Each default guards against a common failure: lost data, memory used up by hostile input, or a program that waits forever. You can change most of them with an option, and each module says so on its page. A change in the code is visible, so a reader sees the decision.

## Refuse a delete without a condition

[`@std.sql`] refuses to delete or update a whole table by accident. A delete needs a condition, or the explicit `all_rows()` for the whole table:

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Write files all at once

[`@std.fs`]'s `write` with `atomic = true` writes a temporary file and renames it over the old one. A reader sees the old file or the complete replacement. It never sees half of the replacement, even if the program stops in the middle.

## Limit what decompression produces

[`@std.compress`] stops decompressing at 64 MiB, unless you pass `max`. A small compressed file can expand to gigabytes. The limit stops such a file from using all the memory.

## Limit what a request can send

[`@std.http.server`] reads at most 64 KiB of request headers, and a request body of at most 4 MiB. Set `body_limit` in `server.app` to change the body limit.

[`@std.net`] stops a line that is longer than 64 KiB, and it returns the code `too_long` instead of reading on.

## Stop a regular expression that backtracks too much

With `match_limit` set, [`@std.regex`] stops a match that needs too much work, and returns the code `limit`. Set it when the pattern runs on text from outside.

## Wait for a locked database, then fail

[`@std.sqlite`] turns on foreign keys and write-ahead logging, and it waits up to 5 seconds for a lock before it fails. Its `untrusted` option limits what SQL can do. Use it for SQL or for a database file that comes from elsewhere.

## Check certificates by default

[`@std.tls`] checks every certificate and every name against the system's trusted roots. The option `insecure = true` skips the checks, and the program then writes a warning to stderr.

## Run programs without a shell

[`@std.process`] runs a program from a list of arguments. It never passes the arguments through a shell, so a file name with a space or a semicolon cannot run another command. Its `timeout` option stops the program and every program it started.

## Keep archives inside their folder

[`@std.archive`] refuses to extract an entry whose path leaves the destination folder, through `..` or through a link.

## Why defaults protect

The alternative is an API that works until the input is unusual, and then fails in a way you did not plan for. Luna's defaults fail early and say why, with a code you can check. You relax a default by writing an option, and the option stays in the code for the next reader.

See also: [Error codes](errors.md) for the codes that these limits return, and [The standard library](std.md) for the convention they follow.
