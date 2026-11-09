---
title: Baze de date
order: 90
---

# Baze de date

Aceste module stochează date într-o bază de date. [`@std.sqlite`] rulează SQL pe o bază de date SQLite. [`@std.sql`] adaugă tabele declarate în Lua, interogări construite din ele și migrări, peste orice bază de date cu un driver. SQLite este inclus.

| Modul | Pentru ce este |
|---|---|
| [`@std.sqlite`] | O bază de date SQLite, cu valori implicite sigure, tranzacții și funcții Lua. |
| [`@std.sql`] | Tabele declarate în Lua, interogări, relații, tranzacții și migrări. |

Folosește [`@std.sqlite`] când vrei SQL propriu-zis. Folosește [`@std.sql`] când vrei tabelele descrise o singură dată, în Lua.

## Vezi și

- [Folosește o bază de date](../guides/database.md): modulele de baze de date în practică.
