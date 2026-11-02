# Plan: @std.url

Spec: [internals/specs/std-url.md](../../../internals/specs/std-url.md).

1. **Test data** — pin servo's rust-url (it carries WPT's
   `urltestdata.json` and punycode tests) in scripts/deps.lock.
2. **Parser** — the state machine, hosts (IPv4, IPv6, opaque, punycode),
   serialization; the WPT tests green but for the IDNA exclusions.
3. **API** — resolve, build, query, encode, decode.
4. **Docs** — AGENTS.md, README, the spec; checkpoint (every suite,
   bootstrap, cross); archive the plan.
