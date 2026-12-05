# Todo: symbiosis (spec: internals/specs/luna-bridge.md)

- [x] **B1: wire** — framing, data writer, strict reader (no load), limits; the SDK's copy kept in step
  - Verify: unit tests, hostile payloads
- [x] **B2: the stand-in engine** — plain Lua 5.1 from deps/lua-5.1.5 built with `luna cc` by the tests
  - Verify: it runs a file with core Lua only
- [x] **B3: host** — `luna bridge serve`: run dir 0700, token, connect FIFO, clients, a box each, --detach, a second serve exits 0, leave after the last client, `[bridge]` in Luna.toml
  - Verify: end to end with the stand-in engine
- [x] **B4: the SDK** — config, luna.std proxies, setup() searcher, handles, errors both ways, call, run, async + update, close/release
  - Verify: end to end
- [x] **B5: engine side** — expose, callbacks while waiting and in update, @std.bridge
  - Verify: end to end
- [x] **B6: init and bridge packages** — `luna bridge init [dir]`, `luna bridge add`, `luna.use`
  - Verify: a fixture package from the local git host under the stand-in engine
- [x] **B7: --dev and bundle** — reload and call log; the scan and the standalone binary
  - Verify: bundle serves a client
- [ ] **B8: docs and review** — docs done (guide + 6 translations, AGENTS.md, roadmap, --llms); pending: reviews, suites, bootstrap — guide (+6), --llms, AGENTS.md, roadmap, errors.md; suites; bootstrap; two adversarial reviewers (Sonnet, Haiku); fixes
