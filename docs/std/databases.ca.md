---
title: Bases de dades
order: 90
---

# Bases de dades

Aquests mòduls guarden dades en una base de dades. [`@std.sqlite`] executa SQL sobre una base de dades SQLite. [`@std.sql`] afegeix taules declarades en Lua, consultes construïdes a partir d'elles, i migracions, sobre qualsevol base de dades amb un controlador. SQLite està inclòs.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.sqlite`] | Una base de dades SQLite, amb valors per defecte segurs, transaccions i funcions de Lua. |
| [`@std.sql`] | Taules declarades en Lua, consultes, relacions, transaccions i migracions. |

Feu servir [`@std.sqlite`] quan voleu el SQL en si. Feu servir [`@std.sql`] quan voleu que les taules es descriguin una sola vegada, en Lua.

## Vegeu també

- [Fer servir una base de dades](../guides/database.md): els mòduls de bases de dades a la pràctica.
