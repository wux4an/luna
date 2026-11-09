---
title: Database
order: 90
---

# Database

Questi moduli salvano dati in un database. [`@std.sqlite`] esegue SQL su un database SQLite. [`@std.sql`] aggiunge tabelle dichiarate in Lua, query costruite a partire da esse e migrazioni, su qualsiasi database con un driver. SQLite è incluso.

| Modulo | A cosa serve |
|---|---|
| [`@std.sqlite`] | Un database SQLite, con impostazioni predefinite sicure, transazioni e funzioni Lua. |
| [`@std.sql`] | Tabelle dichiarate in Lua, query, relazioni, transazioni e migrazioni. |

Usa [`@std.sqlite`] quando vuoi SQL vero e proprio. Usa [`@std.sql`] quando vuoi descrivere le tabelle una sola volta, in Lua.

## Vedi anche

- [Usa un database](../guides/database.md): i moduli di database in pratica.
