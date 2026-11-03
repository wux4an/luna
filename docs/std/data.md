---
title: Tables and iteration
order: 40
---

# Tables and iteration

These modules work with the values that a program keeps: tables, sequences, iterators, numbers and identifiers.

| Module | What it is for |
|---|---|
| [`@std.tablex`] | Helpers for tables: copy, merge, filter, find, count and compare. |
| [`@std.iter`] | Iterators over ranges, strings, tables and lists, and their chains. |
| [`@std.collections`] | Ordered maps, sets, queues, heaps, counters and an LRU cache. |
| [`@std.class`] | Classes with inheritance, and checks of an object's class. |
| [`@std.math`] | Math beyond Lua's math library: clamping, interpolation and integer functions. |
| [`@std.random`] | Random numbers: a seeded generator for tests, and a secure one for secrets. |
| [`@std.uuid`] | UUIDs, ULIDs and time-ordered identifiers. |

Use [`tablex.copy`] to copy a table first, so that a function changes its own copy and not the caller's table.

## See also

- [Organize and filter tests](../guides/tests.md): tables of cases in tests.
- [Hash passwords and encrypt data](../guides/secrets.md): random values that an attacker cannot guess.
