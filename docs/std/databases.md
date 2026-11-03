---
title: Databases
order: 90
---

# Databases

These modules store data in a database. [`@std.sqlite`] runs SQL on a SQLite database. [`@std.sql`] adds tables declared in Lua, queries built from them, and migrations, over any database with a driver. SQLite is included.

| Module | What it is for |
|---|---|
| [`@std.sqlite`] | A SQLite database, with safe defaults, transactions and Lua functions. |
| [`@std.sql`] | Tables declared in Lua, queries, relations, transactions and migrations. |

Use [`@std.sqlite`] when you want SQL itself. Use [`@std.sql`] when you want the tables described once, in Lua.

## See also

- [Use a database](../guides/database.md): the database modules in practice.
