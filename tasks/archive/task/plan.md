# Plan: `luna task`

Spec: [`internals/specs/luna-task.md`](../../internals/specs/luna-task.md).

## Pieces and order

```
T1 schema ([tasks] in Luna.toml) ──→ T2 plan (order, cycles) ──→ T3 runner + command
                                                                    │
                                          T4 luna init's check task ┘──→ T5 docs ──→ T6 review
```

1. **T1, the schema.** `[tasks.<name>]` in `luna.cmd.lib.config`: the
   keys, the name pattern, `script` xor `luna`, a group needs `depends`,
   every `depends` names a task, no cycle (checked on load, the path in
   the message). New codes E10xx. Unit tests in tests/project/unit/config_test.lua.
2. **T2, the plan.** `luna.cmd.task.plan`: names in, the ordered list
   out (depth-first, written order, each once across several names);
   unknown names with suggestions. Pure, unit tested.
3. **T3, the runner and the command.** `luna.cmd.task` (cli.command:
   names, `--dry-run`, `-- args` with one name only, outside a project
   at once) and `luna.cmd.task.runner` (a child per task from the root:
   `luna run <file> args` or `luna <args>`, `LUNA_TASK`, `env`, process
   group, header on stderr, stop at the first failure with its code,
   Ctrl-C). Registered in cmd.lua; i18n; end-to-end tests over a
   fixture project in an empty environment.
4. **T4, `luna init`.** The `check`, `fmt`, `lint`, `test` tasks in the
   template; tests/project/init.sh runs `luna task check` in a new project.
5. **T5, docs.** docs/guides/project-tasks.md (and its six translations; guides/tasks.md is @std.async's),
   docs/reference/toml.md and cli.md (and theirs), `luna --llms`'s
   primer, AGENTS.md (table, layout, gotchas), README.
6. **T6, review.** Suites (`project build lint fmt doc` + the new one),
   `luna lint`, a fresh-context adversarial review, the cross-model
   offer, the plan archived in tasks/archive/task/.

## Risks

- `luna run <file>` from a child must see the project exactly as the
  user's own `luna run` does (root, package.path): run it with the
  root as cwd and check the chunknames in a test.
- Signals: a task's process group must get Ctrl-C and luna task must
  not keep running the next one; reuse what `luna test` does.
- Strict schema on load means a broken `[tasks]` breaks `luna build`
  too: intended (spec), and the message names the task.

## Checkpoints

- After T3: the user tries `luna task` on a real project.
- After T6: every suite, bootstrap (cmd.lua changes what is embedded).
