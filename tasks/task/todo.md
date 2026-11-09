# Todo: `luna task`

- [ ] **T1: schema** — [tasks] keys, names, script xor luna, groups, depends exist, no cycles; E10xx codes
  - Verify: config unit tests (every error, its code, the cycle path)
- [ ] **T2: plan** — order, each once, several names, unknown names with suggestions
  - Verify: tests/build/unit/task_plan_test.lua
- [ ] **T3: runner + command** — children from the root, LUNA_TASK, env, headers, first failure's code, Ctrl-C, --dry-run, -- args, outside a project
  - Verify: end-to-end tests on a fixture project (empty environment); i18n_test
- [ ] Checkpoint A: the user tries luna task
- [ ] **T4: luna init's check task**
  - Verify: tests/project/init.sh runs `luna task check` in a fresh project
- [ ] **T5: docs** — guides/project-tasks.md (+6), reference toml/cli (+6), --llms primer, AGENTS.md, README
  - Verify: luna doc @std --check; llms_test
- [ ] **T6: review** — suites, bootstrap, adversarial review, cross-model offer, plan archived
