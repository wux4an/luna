# Spec: `@std.test` and `luna test`

Status: **implemented** (without `--watch`). Map: [`std.md`](std.md) (ids
`std-test`, `luna-test`). Plan and tasks: `tasks/archive/std/`.

## Objective

Write tests in Lua with `@std.test` and run them with `luna test`, without
installing anything. `luna test` at the root of a project finds and runs every
test, shows each result and exits with code != 0 if any fails,
also if a file crashes.

Luna uses this for its own unit tests (`tests/build/unit/`).

## Scope

**In:** the `@std.test` module; `luna test [paths…] [--filter
<pattern>]`.

**Out:** `--watch` (later, together with `luna run --watch`); parallel
tests; coverage; `before`/`after` hooks; `skip`/`only`.

## `@std.test`

```lua
local test = require("@std.test")

test.describe("json", function()
    test("decodes an object", function()
        test.eq(json.decode('{"a":1}'), {a = 1})
    end)
    test.each({{name = "empty", input = "[]"}}, function(case)
        test.ok(json.decode(case.input))
    end)
end)
```

| Function | Behavior |
|---|---|
| `test(name, fn)`, `test.run(name, fn)` | Runs `fn` with `pcall` and reports the result right away |
| `test.describe(name, fn)` | Groups; nestable; names become `"group > test"` |
| `test.each(cases, fn)` | One test per case; named `case.name` or `"case N"` |
| `test.eq(got, expected, msg?)` | Deep equality of tables; the error points at the path: `at .a[2]: expected 3, got 2` |
| `test.neq(got, other, msg?)` | Negation of `eq` |
| `test.ok(value, msg?)` | Fails if `value` is falsy |
| `test.fail(msg?)` | Always fails |
| `test.raises(fn, pattern?)` | Fails if `fn` raises no error (or if the message does not contain `pattern`, literal search); returns the message |

- Assertions fail with `error(msg, 2)`: the message carries the test's
  `file:line`. An error of the test itself is reported with
  its traceback.
- Live output: `  ✓ name` and `  ✗ name` with the message indented
  below. The test's own output (`print`) shows up in its place.
- An error outside `test()` (in a `describe` or at file level) counts
  as a failed test of the file.
- Outside `luna test` (with `luna run`) the module works the same, without the
  summary or the exit code.

## `luna test`

- **Paths:** files or directories (recursive). Without arguments, `.`.
  Test files: `test_*.lua` and `*_test.lua`; hidden directories are
  skipped. A file passed explicitly runs even if it does not match the
  pattern. If there are none: a message and code 0.
- **`--filter <pattern>`:** a Lua pattern on the full name
  (`"group > test"`); the tests that do not match do not run.
- **Isolation:** one process per file (luna relaunches itself),
  sequential. Each file gets a fresh Lua state, just like
  `luna run`: same `package.path` (the file's directory and its `lib/`),
  same `arg` table. A crash, an `os.exit` or a syntax error does not
  bring the runner down: the file counts as failed.
- **Result:** per file, the path and its tests; at the end
  `N test(s) in K file(s): X passed, Y failed`. Code 0 if everything
  passed, 1 otherwise.

## Technical design

- Pipeline in embedded Lua (`src/cmd/test/*.lua` → `luna.test.*`), like
  `luna build`; `src/cmd/test/test.c` only starts it with the common runtime.
- The parent discovers the files and relaunches `luna test --file <file>
  --report <path>` with `luna.internal.run`. The child runs the file and
  writes `<passed> <failed>` to the report (an `os.tmpname()` of the
  parent); the parent reads it. No readable report = failed file. Standard
  output is not parsed.
- `@std.test` exposes the minimum the child needs (counters and filter)
  under an internal field documented as unstable.

## Testing strategy

- `tests/run/`: `@std.test` fixtures run with `luna run` (marks,
  `file:line`, `eq` diff, `raises`, `each`, nested `describe`).
- `tests/test/run.sh` (empty environment): discovery in directories,
  `--filter`, exit codes, crash / syntax error / `os.exit`
  count as failures, the test's output is kept, no files →
  code 0.
- Dogfooding: `tests/build/unit/*_test.lua` migrated to `@std.test` and
  run with `luna test` in `xmake smoke`.

## Boundaries

- **Always:** the exit code reflects any failure, including that
  of a file that never reported.
- **Never:** discard a test's output; parse stdout to
  get results.

## Success criteria

1. `luna test` at the root of the repo runs Luna's own tests.
2. A file that crashes makes the run fail.
3. All of the above with an empty environment (`env -i`).
4. `xmake smoke` and `xmake bootstrap` green.

## Decisions

1. One process per file, sequential: real isolation, output in order.
   Parallelism is left for later (possible with `internal.run`).
2. Results through a report file, not through stdout.
3. `--watch` is left for a spec shared with `luna run --watch`.

### Taken during implementation

4. **The report goes through `--report`, not through an environment variable**: Lua 5.1
   cannot change a child's environment. `--file`/`--report` are internal and
   do not show up in the help.
5. **A file that exits before reporting** (`os.exit`, crash) counts as
   one failure and its passed tests do not add up: the parent cannot know
   how many ran.
6. **Assertion errors are a table inside a test and a string
   outside**: that way `test.eq` at file level (or with `luna run`) gives a regular
   error with `file:line`, and inside `test()` it carries no traceback. The
   test's own errors do carry one, cut at the `xpcall` of `@std.test`.
7. The fixtures that fail on purpose do not match `*_test.lua`: `luna test`
   at the root of the repo runs everything it finds (the unit tests of
   `luna build` and the passing fixtures).
8. Luna's own unit tests (`tests/build/unit/`) migrated to `@std.test`; their
   `assert`s stay (they fail with a traceback inside `test()`).

## Nested projects

Discovery enters the directories under a path it is asked to walk, except a
directory that has its own `Luna.toml`: that is another project (a fixture, a
vendored package), and its tests belong to it. A path given by name is entered
whatever it holds, so `luna test tests/fixtures/app` or `luna test` run inside
it still work (decision of internals/specs/repo-build.md, 15).
