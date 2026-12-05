# Plan: the REPL

Specs: internals/specs/std-sandbox.md (the box) and internals/specs/luna-repl.md (the REPL, `luna -e`,
`luna -`). Task list: todo.md.

## Order and why

1. **The box first (R1–R5).** The REPL's isolation, Ctrl-C and the waiting of tasks while typing all
   rest on it, and Symbiosis needs it later. R1 moves the value copying of async.thread into a header
   so both use one implementation (no second copier to keep right).
2. **`-e` and `-` (R6)** are small, independent of the box (decision 3 of luna-repl.md) and give the
   user something to try at checkpoint A.
3. **The REPL from the inside out.** Pure input logic (R7), then a REPL without a terminal (R8: every
   behaviour except editing is testable on a pipe), then history (R9), then the editor (R10) and
   completion (R11), then commands and projects (R12).
4. **Docs and an adversarial review (R13)**, focused on the box's escapes and limits.

## Risks

- **The memory limit and `pcall`.** Lua 5.1 lets a `pcall` inside the box catch "not enough memory".
  The box marks itself when the limit is crossed and refuses further allocations past a small reserve
  until the call returns to the boundary, which then reports `memory`.
- **The hook and C functions.** A blocking C call stops neither the timeout nor the interrupt. @std's
  waits go through @std.async when it is loaded, and the agent loads @std.async in the box, so the
  hook runs again. The double Ctrl-C quits in the remaining cases.
- **Output from tasks while typing.** The editor redraws its line after each pump that wrote to the
  terminal. It cannot know about every write, so it redraws after every pump that ran a task.
- **Start time.** `luna` alone must start fast. The @std model loads lazily, the project model in the
  background, and the box is made once.

## Delegation

Each slice is TDD (failing test first), run under `taskset -c 1-3 nice -n 10`, rebuilt with
`flock /tmp/luna-xmake.lock taskset -c 1-3 nice -n 10 xmake`, and committed locally with Conventional
Commits. No names with hyphens in code, flags, modules or keys. Every message goes through `t()`, with
its six translations.
