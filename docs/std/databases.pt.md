---
title: Bancos de dados
order: 90
---

# Bancos de dados

Estes módulos guardam dados em um banco de dados. [`@std.sqlite`] roda SQL em um banco SQLite. [`@std.sql`] acrescenta tabelas declaradas em Lua, consultas montadas a partir delas e migrações, sobre qualquer banco de dados com um driver. O SQLite vem incluído.

| Módulo | Para que serve |
|---|---|
| [`@std.sqlite`] | Um banco de dados SQLite, com padrões seguros, transações e funções Lua. |
| [`@std.sql`] | Tabelas declaradas em Lua, consultas, relações, transações e migrações. |

Use [`@std.sqlite`] quando quiser o próprio SQL. Use [`@std.sql`] quando quiser descrever as tabelas uma única vez, em Lua.

## Veja também

- [Use um banco de dados](../guides/database.md): os módulos de banco de dados na prática.
