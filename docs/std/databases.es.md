---
title: Bases de datos
order: 90
---

# Bases de datos

Estos módulos guardan datos en una base de datos. [`@std.sqlite`] ejecuta SQL sobre una base de datos SQLite. [`@std.sql`] añade tablas declaradas en Lua, consultas construidas a partir de ellas y migraciones, sobre cualquier base de datos con un driver. SQLite está incluido.

| Módulo | Para qué sirve |
|---|---|
| [`@std.sqlite`] | Una base de datos SQLite, con valores seguros por defecto, transacciones y funciones de Lua. |
| [`@std.sql`] | Tablas declaradas en Lua, consultas, relaciones, transacciones y migraciones. |

Usa [`@std.sqlite`] cuando quieras el SQL en sí. Usa [`@std.sql`] cuando quieras describir las tablas una sola vez, en Lua.

## Ver también

- [Usa una base de datos](../guides/database.md): los módulos de bases de datos en la práctica.
