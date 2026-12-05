# Spec: the REPL, `luna -e` and `luna -`

Status: **draft** (2026-12-04). Roadmap: item 6.1 of `tasks/roadmap.md`. Builds on `@std.sandbox`
(internals/specs/std-sandbox.md).

## Objective

The best REPL there is, for Lua:
- it knows when a statement is complete;
- it colours code as you type, in Lite XL's colours;
- it completes names from what is really there and from luna doc's model;
- `:doc` shows the documentation inline;
- history is kept across sessions;
- results print as readable tables;
- an @std.async task is waited at the prompt;
- started inside a project, the project's modules can be required.

With it comes code without a file: `luna -e 'print(1 + 1)'` (Python's `-c`) and `luna -` (a program
on stdin).

Who: anyone trying an idea or an @std module, exploring a project's modules, or teaching Lua. Also
agents (`luna repl` on a pipe is plain, line by line, and scriptable).

## Command line

```
luna repl                  the REPL
luna                       the REPL too, when stdin and stdout are terminals (otherwise: the help, as today)
luna -e <code> [args…]     run <code> as a chunk, then exit
luna - [args…]             run the program read from stdin, then exit
luna run - [args…]         the same as `luna -`
```

- `-e` and `-` run like `luna run <file>`, with the same runtime, `arg`, exit codes, traceback and pump
  of @std.async at the end. The chunk names are `=(command line)` and `=stdin`. Inside a project (the
  current directory or above has a `Luna.toml`), modules are found as `luna run` finds them: the
  entry's directory, its `lib/`, `.luna/deps`, and the build script's modules. Outside a project, from
  the current directory.
- `arg[0]` is `-e` or `-`, and the rest of the arguments are `arg[1…]` and `...`.
- `-e` and `-` are luna's flags, as `--explain` and `--tour` are. They run outside @std.cli's parsing
  when they are the first argument: like the fast path of `luna run <file>`, they start in about
  10 ms.

## The REPL on a terminal

```
luna 0.1.0 · Lua 5.1 · :help for help
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   reads a whole file
> for i = 1, 3 do
…   print(i)
… end
1
2
3
> {name = "luna", tags = {"lua", "c"}}
{name = "luna", tags = {"lua", "c"}}
> async.spawn(function() async.sleep(1) return 42 end)
42                              (a task is waited)
> :doc @std.fs.read
… luna doc's terminal page …
```

### Input

- **Complete or not.** On Enter the input is compiled. If it fails only because the input ends too
  early (Lua's message ends in `'<eof>'`), the input continues on the next line with the `…` prompt,
  indented by the open blocks. Alt-Enter always adds a line. On a continuation line, an empty line
  followed by Enter runs what is there anyway, and the error shows.
- **An expression shows its value.** The input is first tried as `return <input>`. If that compiles,
  the values are printed; if not, it runs as a statement. `x = 1` prints nothing; `x` prints `1`.
- **Locals live on.** A top-level `local` of an entry is visible to the next ones: `local fs = …` on
  one line, `fs.read` on the next. The REPL rewrites a top-level `local a, b = …` and
  `local function f` (at depth 0, found on the tokens) into the session's locals. These are a table
  read before the globals and never seen as globals by code that was loaded from files.
- **Colours as you type.** The line is redrawn with luna's highlighter (`luna.cmd.lib.highlight`, Lite
  XL's tokenizer) in the colours of `luna --explain`'s code blocks. A bracket next to the cursor and the
  one that closes it are shown in bold.
- **Editing.** Emacs keys, as readline has them:
  - moving: arrows, Ctrl-A/E, Alt-B/F, Home and End;
  - deleting: Ctrl-W, Ctrl-U, Ctrl-K, Alt-D, Ctrl-Y (paste the last kill);
  - Ctrl-L clears the screen. Ctrl-C clears the input when it has text, and quits on an empty input; Ctrl-D
    quits on an empty input (decision 29). Both end the REPL as `:quit` does: the same goodbye, status 0.
  - Bracketed paste brings a multi-line paste in as one input.
  - Widths are those of @std.tty (`tty.width`): CJK and emoji keep the cursor in place.
- **History.** Up and Down move through earlier entries that start with what is typed (the fish way);
  Ctrl-R searches. A multi-line entry is one entry. History is kept in
  `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`): mode 0600, the last 1000 entries,
  appended after each entry, so two REPLs do not erase each other's. An entry that starts with a space
  is not kept, as in shells.

### Completion (Tab)

- **Names.**
  - What the session really has: its locals, its globals, and the fields of the value before a `.` or
    `:`. The REPL reads tables with `rawget`/`next` and follows `__index` only when it is a table. It
    never calls a function to complete.
  - Inside `require("…")`: @std's modules (`@std.` and `std.`), the project's modules (from its
    `package.path` directories), and dependencies (`.luna/deps`).
- **One candidate** is inserted. **Several** insert their common prefix and show a menu under the line:
  the names in columns, the selected one with its kind and its one-line summary. Tab and the arrows move
  in the menu, Enter takes the name, Escape closes the menu.
- **Summaries and signatures** come from luna doc's model. For @std it is loaded on the first Tab, from
  luna doc's cache (the same model `luna doc @std.x` reads). For the project it is built in the
  background on start, and on a cold cache the menu works without summaries until the model is ready.
  When the cursor is inside a call of a documented function, its signature is shown dimmed after the
  line, as a hint.

### Results

- Values are printed with `@std.fmt.inspect` (colours on a terminal, depth 4, 100 items per table).
  Several values are separated by tabs, as `print` separates them.
- A function prints as `function: <name>(<params>)`, with its summary when the model knows it.
- A list of records (tables with the same string keys) of 2 to 200 items prints as a table
  (`@std.fmt.table`) when it fits the terminal's width. Otherwise it prints with `inspect`.
- `_` holds the first value of the last result. `_1`, `_2`… hold the last result's values.
- An error prints in luna's style:
  - E0001's colours, with the message and the traceback inside the entry only (the REPL's own frames
    cut);
  - for a syntax error, the input's line with a caret.

### Async

- The session's code runs in a box of @std.sandbox. @std.async loaded in the session works there.
- **A task is waited.** A top-level expression whose value is an @std.async `Task` is waited, and the
  task's results are printed. Ctrl-C stops the wait, and the task goes on. Assign the task to keep it
  without waiting (`t = async.spawn(…)`).
- **Tasks keep running while you type.** The editor waits for a key through the box
  (`box:wait_readable(0)`), so tasks started at the prompt run in between. Their output is written above
  the prompt, which is drawn again after it.

### Ctrl-C while code runs

Ctrl-C while an entry runs interrupts it (`box:interrupt()`). The REPL prints `interrupted` and goes
back to the prompt, with the session as it was: what ran before the interruption stays. A second
Ctrl-C within 1 s, when the box does not stop (a C function that blocks), quits the REPL with 130.

### Commands

| Command | Does |
|---|---|
| `:help` | The keys and the commands: two sections, `Keys` (terminal only) and `Commands`, each a bold heading and one item per line (decision 29) |
| `:doc <name>` | luna doc's terminal page for a name: `@std.fs.read`, a project's `greet.hello`, a session value's documented name |
| `:load <file>` | Runs a file in the session (its locals stay its own, its globals become the session's) |
| `:reload [module]` | Forgets a module (`package.loaded`), or every module loaded from the project's files |
| `:reset` | A new box: no globals, no locals, no modules |
| `:clear` | Clears the screen |
| `:quit` | Quits (Ctrl-D and Ctrl-C on an empty input too) |

A command is recognised only at the start of an input. A line such as `:x()` is not Lua at the top
level either way.

### In a project

When started inside a project, the box's `package.path` is the project's, as `luna run` makes it:
- the entry's directory and its `lib/`;
- `.luna/deps`, with the mirror checked and synced as `luna run` does;
- the build script's modules (`build.lua` run in debug mode first, when it has one).

The entry itself is not run. A project with native C modules: the REPL says that those modules cannot
be required in the REPL (luna loads no shared object) and goes on.

## The REPL on a pipe

`luna repl` whose stdin is not a terminal reads entries line by line:
- the same completeness rule;
- the same results, without colours or editing;
- no history;
- the prompts are written only when stdout is a terminal.

The REPL exits 0 at the end of input, or 1 if the last entry failed. This is how the tests drive it,
and how an agent can use it.

## Errors (codes in the registry, E13xx)

Code for `-e` with no code after it; `-` when stdin is a terminal (nothing to read: use `luna repl`);
history that cannot be written (a warning, once); a native module required in the REPL.

## Project structure

```
src/cmd/repl/repl.lua       the cli.command
src/cmd/repl/loop.lua       the loops: a pipe, and the terminal's editor
src/cmd/repl/session.lua    a box with the agent loaded: what an entry does from outside (check, run, show)
src/cmd/repl/editor.lua     the line editor on @std.tty: keys, redraw, history, menu, hints
src/cmd/repl/complete.lua   completeness (incomplete input), the `return` try, the locals rewrite
src/cmd/repl/agent.lua      code loaded into the box: running an entry, inspecting results, waiting tasks,
                            the names for completion (read without calling functions)
src/cmd/repl/names.lua      completion outside the box: require strings, @std and project names, the model
src/cmd/repl/history.lua    the history file
src/cmd/repl/show.lua       results and errors as the terminal shows them
src/cmd/main.c              `luna -e` and `luna -` before the app (runtime, like `luna run <file>`)
tests/repl/                 unit tests (completeness, rewrite, history, names, show) and end to end:
                            pipe sessions, pty sessions (tests/std/tty_data/pty_helper.c), -e and -
```

## Testing strategy

- **Unit (`luna test`).**
  - Completeness: incomplete inputs (blocks, strings, long strings, comments, `(`) against complete
    ones and errors.
  - The locals rewrite.
  - History: the file, concurrent appends, the limit, entries starting with a space.
  - The names of `require` strings.
  - Results: tables of records, functions with signatures.
- **End to end on a pipe.** A session's output; errors keep the session alive; `_`; locals across
  entries; async tasks waited; `:reset`, `:load`, `:doc`; a project's modules.
- **End to end on a pty.** Colours, multi-line input, Tab with one candidate and with a menu, Up/Down
  history, Ctrl-C of a `while true do end`, Ctrl-D, bracketed paste, a resized terminal.
- **`-e` and `-`.** Output, `arg`, exit codes, errors with their chunk names, a project's modules, the
  ~10 ms start.
- luna's catalogs: every new message in six languages.

## Boundaries

- Always: the person's code runs in the box, luna's own code outside it; completion never runs the
  person's functions.
- Ask first: running the project's entry on start; a configuration file for the REPL (keys, colours).
- Never: a shell escape (`:!cmd`); loading shared objects.

## Decisions

1. **The line editor is luna's, in Lua on @std.tty, not a C library (2026-12-04).** linenoise,
   isocline and replxx were considered. Each one blocks in C while it reads keys. Then tasks started
   at the prompt could not run while the person types, and the highlighter and the completion would be
   callbacks into Lua from C. @std.tty already has raw mode, key decoding, widths and the cursor;
   luna's highlighter has the colours. The editor stays internal (`luna.cmd.repl.editor`) until a
   program needs one: @std.cli's prompts could use it later.
2. **`luna` alone starts the REPL on a terminal (2026-12-04),** as python, node and deno do. On a pipe
   it still prints the help.
3. **`-e` and `-` run like `luna run`, not in a box (2026-12-04).** Nothing else runs beside them, so
   there is nothing to keep apart. They get the same runtime as a file, including the pump of
   @std.async and the exit code. The box is for the REPL, where luna's editor runs beside the person's
   code.
4. **`-e` and `-` in main.c (2026-12-04, R6).** `luna -e <code> [args]` and `luna - [args]` run in
   `luna_cmd_run_inline` (src/cmd/run/run.c) from main.c, before the command line, with the runtime and
   reporter of `luna run <file>`. They take the command line only when it must act: `-e` with no code
   (E1301), `-` with a terminal as stdin (E1302, checked with `isatty`), or a project whose `Luna.lock` has no
   valid mirror (`project_fast_dir`, the same test as `luna run <file>`, on the current directory):
   then `luna.cmd.inline` makes the mirror (`deps.project.ensure`) and runs the code with
   `native.run_inline`. The chunk names are `=(command line)` and `=stdin`; `arg[0]` is the flag; the
   modules are found from the current directory and its `lib/`, plus `.luna/deps` (`luna_runtime_use_root`
   with the nearest project root, or the current directory when there is none).
5. **`build.lua` does not run for `-e` and `-` (2026-12-04, R6).** Like `luna run <file>`, they never run the
   build script, so the modules it generates are not there. The REPL (R12) is where the project's build
   script is honoured, as the spec says; `-e` is the fast, plain way to run a line.
6. **`-` reads all of stdin first (2026-12-04, R6),** up to the end, then runs it: the program sees an empty
   stdin, and a first line starting with `#` is skipped (like a script's shebang), keeping line numbers.
7. **Errors of `-e` and `-` use the E13xx range (2026-12-04, R6):** E1301 `inline-code-missing`, E1302
   `stdin-is-terminal`, both exit 1 with `ui.fail`. The warnings of the REPL (history that cannot be
   written, a native module) take W13xx numbers when R9 and R12 add them.
8. **How an entry is told apart (2026-12-05, R7).** `complete.check` tries `return <input>` first (an
   expression), then the input as a statement, with Lua's own `loadstring` and the chunk name `repl`. An
   input is *incomplete* when either attempt fails with a message ending in `near '<eof>'`: blocks, long
   strings and comments, open brackets and operators. A plain string left open is the exception: Lua says
   `<eof>` for it too, but the REPL calls it an error unless the text ends with a backslash (nobody wants a
   prompt that waits for a quote). When both attempts fail the statement's error is shown, except for an
   input that can only be an expression (it starts with `{`, a quote, a digit or a long bracket): then it
   is the expression's.
9. **Locals are a table read before the globals (2026-12-05, R7, R8).** `complete.locals` removes the `local`
   of `local a, b = …` and `local function f` at depth 0, found on a small lexer (words, depth by
   `if do function repeat` against `end until`; strings, comments and numbers skipped), and turns a `local`
   with no value into an assignment of nils; line numbers do not move. The agent runs each entry with an
   environment table that reads and writes the declared names in a `locals` table and any other name in the
   box's globals, so code loaded from files (their environment is the globals) never sees them, and a later
   `x = 2` assigns the local, as Lua would. *Corrected 2026-12-05 (review fixes):* a new name starts as the value
   that was visible before the entry (`local print = print`, `local x = x + 1` read the global on their right),
   and a name is declared for good only when its entry succeeds (a failed `local print = error("boom")`
   leaves `print` as it was: the agent undoes the declarations at the next call, since the entry is not run
   under a `pcall`, which would lose its traceback). **Stated deviations from Lua**, which are not emulated:
   a name declared again (`local x = 1`, `function f() return x end`, `local x = 2`, `f()`) is one variable,
   so `f()` gives 2 where Lua gives 1; and a later `local function h` is visible to a function defined
   earlier. Each entry is its own chunk in Lua: a session's locals are a table, not upvalues.
10. **An expression runs wrapped (2026-12-05, R8).** The agent compiles
    `local P = ...; return (function(...) return P(<input>\n) end)()` and calls it with a function that
    returns its arguments (*corrected 2026-12-05:* it was `return (...)(<input>\n)`, which made the input's own
    `...` the helper): the input's calls are not tail calls, so a traceback keeps their frames (`return g()`
    would hide `g`), the line break stops a trailing comment from eating the parenthesis, and the input's `...`
    is empty. If the wrapper does not compile (an input ending in `;`) the plain `return <input>` runs, with
    the session's environment as the rest do.
11. **Results are inspected inside the box (2026-12-05, R8).** A function or userdata cannot cross, so the
    agent returns for each value its `fmt.inspect` text (depth 4, 100 items, colours when the terminal has
    them) and, for a list of 2 to 200 records with the same string keys and plain values, the cells as text
    (control characters shown as `\xNN`). `show.values` draws the records with `fmt.table` when they fit the
    terminal's width (80 on a pipe). A function is shown with `tostring` until the documentation model gives
    its signature (R11). `_` and `_1`… are globals of the box; an entry with no values keeps them.
12. **A pipe keeps blank lines inside an open entry (2026-12-05, R8).** The terminal's rule (an empty line
    runs what is there anyway) is for a person who needs a way out of a mistake; a script has none, and
    blank lines inside a function are normal, so on a pipe they are part of the entry. Input that ends
    inside an entry is the error of Lua for it, and the status is 1. After each entry the box's ready tasks
    run (`box:pump()`); a task nobody waits for does not hold the REPL at the end of the input.
13. **Errors (2026-12-05, R8).** `show.failure` classifies the message with luna's registry (`classify.error`)
    and draws it with `render.pretty`, which takes the entry's lines (`lines`) when the source is not a file:
    the location is `repl:<line>`, the caret is under what the message is near (the end of the line for
    `<eof>`, a runtime error's whole line), and the traceback keeps the frames before the agent's. An error
    that crossed as a table is shown with `fmt.inspect`.
14. **E1302 points to the REPL (2026-12-05, R8).** The message of `luna -` on a terminal ends with
    `or run luna repl`, and the code's explanation says where the REPL is (`luna repl`, or `luna` alone).
15. **The history file (2026-12-05, R9).** One line per entry; a line break inside an entry is `\n` and a
    backslash `\\`; the file is created 0600 (its directories with the default mode) and each entry is one
    `fs.append`, so concurrent REPLs interleave whole entries. The same entry twice in a row is kept once
    (shells' `ignoredups`). Opening reads the last 1000 lines; a file that holds more than 1500 is
    rewritten (atomically) with those, which can lose an append made in the same instant by another REPL.
    A history that cannot be written warns once with W1301 (`luna.cmd.repl.loop.history`) and goes on in
    memory. A pipe session has no history.
16. **The editor redraws everything on every key (2026-12-05, R10).** `Editor:render()` goes back up to the first row
    it drew (relative `\27[nA`), erases to the end of the screen and writes the rows again, then places the
    cursor with `\r` and `\27[nC`. Painting is cheap at the size of an input and it needs no state about what is
    on the screen; only relative moves are used, so scrolling does not matter. The editor wraps lines itself
    (`tty.width` per character, a wide one never splits, a cursor at the end of a full row is on the next one),
    so it never relies on the terminal's pending wrap. A resize redraws from the old cursor row with the new
    width (a terminal that reflows its text leaves it a little off, as every line editor).
17. **Keys (2026-12-05, R10).** Besides the spec's: Ctrl-B/F/P/N are the arrows, Ctrl-Left/Right and Alt-Backspace
    work as words, Ctrl-U cuts to the start of the line (at its start, the line break before), Ctrl-K to the end
    (at its end, the line break), Ctrl-W cuts back to a space and Alt-Backspace back to a non-word character. Up
    and Down move between the lines of a multi-line input and go to the history only at the first or last line; a walk
    that began (what is typed up to the cursor is the prefix) goes on through multi-line entries. Tab indents by two
    spaces at the start of a line until completion exists (R11). Enter with the input incomplete adds a line at the
    end, indented by the blocks and brackets that are open (`complete.depth`); an empty line after a line of an
    open input runs it, and the error shows. Ctrl-R: the query matches a substring, Ctrl-R again goes back, Enter takes
    the match into the input (it does not run it), Escape or Ctrl-G or Ctrl-C give it up, any other key takes the match
    and does what it does.
18. **Tasks and the editor (2026-12-05, R10).** The editor waits with `box:wait_readable(0)` and, when the agent says
    tasks are alive, with a 0.1 s tick. The agent wraps `print` and `io.write` in the person's globals: after
    `arm(up)` the first output erases the editor (`up` rows up, `\r`, erase to the end of the screen) and the loop,
    on seeing `printed`, ends the line if the output did not, and draws the editor below. Output that does not go
    through those two functions (a file object, an @std module) is not seen until the next key. After an entry, a last
    byte that is not a line break gets one before the prompt.
19. **Ctrl-C (2026-12-05, R10).** `tty.raw` wraps the reading of one entry only. An entry runs in the normal mode of the
    terminal, so Ctrl-C is a SIGINT; its handler calls `box:interrupt()` and, when it runs again within a second, ends
    the REPL with 130. Handlers run on the box's ticks, so a call stuck inside one C function never reaches
    them: the REPL cannot end that one either (a limit of Lua without a thread), and that remains for Ctrl-\.
    On the editor's prompt Ctrl-C is a key: it clears the input, or quits on an empty one (decision 29).
20. **`:quit`, `:help`, `:clear` (2026-12-05, R10).** The banner promises `:help`, so these three exist on the terminal
    (`luna.cmd.repl.loop`); the others of the spec's table (`:doc`, `:load`, `:reload`, `:reset`) are R12.
21. **`luna repl` skips the command line (2026-12-05, R10).** `src/cmd/cmd.lua` looks at `arg` before it requires the
    other commands: `luna repl`, and `luna` alone with a terminal on both sides, return a tiny app that starts the REPL.
    About 20 ms to the first prompt instead of 52 (the full app costs 49 ms for `luna version`). `luna repl --help` and
    the rest take the whole app.
22. **Completion (2026-12-05, R11).** `names.context` finds on the text before the cursor what is being completed (a name,
    the fields or methods of a path, a `require` string) and `names.complete` asks the agent for the names (`rawget`/`next`,
    `__index` only when it is a table, no function called) and, for modules, reads the directories of `package.path` and
    @std's sources or library. The box's `package.loaded` is a view that cannot be listed, so the agent wraps `require` and
    remembers which table came from which module name (`@std.fs`; `std.fs` is the same), which is how a value gets its
    documented name (`api.qualify`: a module, or a function that is a field of one). Tab inserts one candidate, or the
    common prefix and a menu under the line (names in columns, six rows at most, paged, the selected one inverse, a detail
    line with its signature, kind and summary); Tab and the arrows move, Enter takes, Escape closes, any other key closes it
    and does its own work.
23. **The documentation is an index built by a child process (2026-12-05, R11).** luna doc's model for @std (and the
    project's) is built (or read from luna doc's cache) by a `luna -e` child that writes a plain index
    (`names.index`: name -> kind, summary, parameters) as JSON to a file; the REPL polls the child on the editor's tick
    (0.1 s while one is running) and redraws the menu and the hint when it arrives. Nothing in the editor waits for it. @std's
    starts on the first Tab or the first call the cursor is inside of; the project's at the start of a REPL on a terminal. A pipe
    waits for the index it needs for a function result (`blocking`), a terminal never does. A function result prints as
    `function: @std.fs.read(path, opts?)   summary` when the index knows it. The hint (dim, after the last line, cut at the
    width) is the same signature and summary of the function the cursor is inside of.
24. **Commands (2026-12-05, R12).** `luna.cmd.repl.commands` runs `:help`, `:doc`, `:load`, `:reload`, `:reset`, `:clear` and
    `:quit` for the terminal and the pipe: a command is a single line that starts with `:` and a known name; anything else
    is Lua. `:doc` is luna doc's terminal page in-process (a session's own name, `fs.read` with `fs` a local, is replaced by
    its documented one; outside a project only @std's names exist). `:load` runs a file with the session's globals under the
    chunk `@<path>`; `:reload` forgets the modules of the project that are loaded (or the one named); `:reset` makes a new box
    with the project's modules. New codes: E1303 (a command needs an argument), E1304 (`:load` cannot read the file),
    W1302 (native modules cannot be required).
25. **A project (2026-12-05, R12).** `luna.cmd.repl.project` runs before the box is made, since a box takes the program's
    `package.path` and root as they are: the project's `.luna/deps` mirror is made, `build.lua` runs for the host in debug
    mode and `luna.internal.use_root` sets the entry's directory, its `lib/`, the dependencies and root-relative chunk
    names, as `luna run` does; the entry is not run. The modules `build.lua` generated are given to the box as
    `package.preload` loaders (`api.modules`), because the box's preload is the program's at start. Outside a project the
    directory is the current one.
26. **A second Ctrl-C that no instruction sees (2026-12-05, R12).** Decision 19's limit is lifted in C: @std.signal's core has
    `escalate(name, seconds, status)`, and its handler, when it gets that signal twice within the window while the Lua
    handler of the first has not run (`settle()` says it did), writes a line break and `_exit(status)`; so a pattern match
    gone wrong inside one C function ends the REPL with 130, and a first Ctrl-C that the box answers never does. The entry
    arms it for its run only.
27. **The welcome is a plaque, the goodbye a line (2026-12-05).** After an old luna that showed the Apollo 11 plaque.
    `luna.cmd.repl.banner` draws, on a terminal with colour that is at least as wide as the frame, a rounded frame
    (`╭─╮ │ ╰─╯`, dim) around the plaque's four lines centred (translated: the frame is laid out from the translated
    widths with `tty.width`, 38 columns at least), today's moon as a glyph in the top border (the phase from the synodic
    month, 29.530588853 days from the new moon of 2000-01-06 18:14 UTC, rounded to eight phases) and `luna <version> ·
    Lua 5.1` in the bottom border in the accent colour (the blue of luna's links), and under it one dim line, `:help for
    help · Ctrl-D to leave`. On July 20 the top border adds `<n> years ago today`. A narrower terminal, or one without
    colour (`tty.colors` 0, `NO_COLOR`), gets the old one-line banner, with no colour codes; a pipe prints no banner.
    `luna repl -q` / `--quiet` skips the welcome and the goodbye. The goodbye (`:quit`, Ctrl-D; terminal only) is
    `Mission complete. Safe travels, astronaut.` in the accent colour, and `Houston, we had a problem. Safe travels,
    astronaut.` when the last entry (or command) failed. The date comes from one function, `banner.today`, which reads
    `LUNA_REPL_DATE=YYYY-MM-DD` (noon UTC) when it is set; `LUNA_REPL_BANNER=line` forces the one-line welcome (the pty
    tests use it so that their screens keep their rows). No randomness: the same day gives the same banner.
28. **Fixes from two adversarial reviews (2026-12-05).**
    - *Terminal text.* Nothing the program or the box prints to the person's terminal can carry a command to
      it: a message is shown with its control characters (C0 but the line break and the tab, DEL, the C1 pair
      `\194\128`-`\194\159`) written `\xNN` (`show.failure`, also the entry's lines under the caret); the names that
      completion offers are identifiers only (`^[%a_][%w_]*$`); the editor draws a control byte of a history
      entry as `\xNN`. On TERM and HUP the editor writes `ESC [ ? 2004 l` (bracketed paste off) before the
      terminal is given back, as it does on a normal return.
    - *Ctrl-C.* `:load`, `:reload` and `:doc` run under the same INT handler and 130-escalation as an entry
      (`loop.guarded`): the first Ctrl-C stops `:load`'s code in the box (`interrupted`), and raises in luna's
      own code for `:doc`.
    - *Keys.* `@std.tty`'s `read_key` completes an escape sequence that a read cut (ESC, `ESC [`, `ESC O`
      at the end of what was read) with a read of at most 30 ms before it decodes; a lone Escape key costs
      that wait.
    - *`require` in the box.* A module that is not found gives Lua's message and the line of the entry; the
      agent's wrapper passes `1` as a second argument so the error names the caller, not the wrapper; the
      traceback loses the agent's and boot's frames wherever they are (std-sandbox.md, decision 16).
    - *Completion.* A string's methods are read with `rawget` from the string library as it was when the
      agent loaded: the person's `__index` is never called by the editor.
    - *Errors without a value.* `error(nil)` shows `(error without a message)`, as `luna -e` does.
    - *Pipes.* `luna repl --timeout <seconds>` limits each entry (the box's `timeout`; 0 or none: no limit),
      on a terminal and on a pipe; stdout is flushed after every entry; a first line starting with `#!` is
      skipped as `luna -` skips it. On a pipe a top-level task value is waited, so a task that never ends
      hangs the session unless `--timeout` is given: assign the task (`t = async.spawn(...)`) to keep it
      running without waiting.
    - *History.* An existing history file is made 0600 when opened; an entry whose line is over 64 KiB is
      kept in the session and not written, and such a line in the file is skipped; the file is read from its end
      (a window of 256 KiB, four times larger until it holds 1.5 times the limit in lines, 32 MiB at most), and
      a file longer than that window is written again with the entries that are kept.
29. **Ctrl-C on an empty input, and the help's layout (2026-12-05).** Ctrl-C on an empty input ends the REPL exactly as
    Ctrl-D does: `Editor:key` returns `"eof"` for it, the loop ends, the goodbye is the one of the last entry and the
    status is 0. With text Ctrl-C clears the input as before; while code runs it interrupts the code (decision 19).
    `:help` prints two sections. `Keys` (terminal only) and `Commands` each start with a heading in bold; then one
    item per line: the key (or command) in the accent colour of the banner, padded to the widest key of its section
    (measured with `tty.width`), a gap of two columns, the description in plain text. Every description is a
    `t("…")` message with its six translations; the key names are not translated. No colour codes when colours are
    off (a pipe, `NO_COLOR`, `tty.colors` 0). A description too wide for the terminal's columns wraps under itself,
    aligned on the same column; a pipe has no width and never wraps.
30. **`luna run -` is `luna -` (2026-12-05).** A file named `-` is never meant: `luna run -` reads the program from
    stdin like `luna -` and `luna fmt -`. main.c takes it on the same fast path (`luna_cmd_run_inline`, the
    arguments after `-` are the program's, `arg[0]` is `-`, the chunk is `=stdin`); the command line's `luna run`
    (`src/cmd/run/run.lua`) hands it to `luna.cmd.inline` when flags came before the `-` (`luna run --no-lint -`),
    which gives E1302 on a terminal and the project's dependencies as `luna -` does. `--watch` with it is a usage
    error (there is nothing to watch: stdin is read once).
