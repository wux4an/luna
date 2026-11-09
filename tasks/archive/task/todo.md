# Todo: `luna task`

- [x] **T1: schema** — [tasks] keys, names, script xor luna, groups, depends exist, no cycles; E10xx codes
  - Verify: config unit tests (every error, its code, the cycle path)
- [x] **T2: plan** — order, each once, several names, unknown names with suggestions
  - Verify: tests/build/unit/task_plan_test.lua
- [x] **T3: runner + command** — children from the root, LUNA_TASK, env, headers, first failure's code, Ctrl-C, --dry-run, -- args, outside a project
  - Verify: end-to-end tests on a fixture project (empty environment); i18n_test
- [x] Checkpoint A: approved by the user after Claude tried it (2026-11-09)
- [x] **T4: luna init's check task**
  - Verify: tests/project/init.sh runs `luna task check` in a fresh project
- [x] **T5: docs** — guides/project-tasks.md (+6), reference toml/cli (+6), --llms primer, AGENTS.md, README
  - Verify: luna doc @std --check; llms_test
- [x] **T6: review** — suites, bootstrap, adversarial review, cross-model offer, plan archived
  - Done: every suite but cross (qemu skipped by the user), bootstrap gen 2 == gen 3; an adversarial
    review found 9 problems (a task reading the terminal hung; `luna = ["task", …]` recursion; signal
    numbers; NUL in env; desc control characters; LUNA_TASK overridable; args to a group; wording), all
    fixed (spec decisions 11–16); a test bug found under gen3 fixed (ea47390).
