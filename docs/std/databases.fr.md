---
title: Bases de données
order: 90
---

# Bases de données

Ces modules stockent des données dans une base de données. [`@std.sqlite`] exécute du SQL sur une base SQLite. [`@std.sql`] ajoute des tables déclarées en Lua, des requêtes construites à partir d'elles, et des migrations, sur n'importe quelle base disposant d'un pilote. SQLite est inclus.

| Module | À quoi il sert |
|---|---|
| [`@std.sqlite`] | Une base SQLite, avec des valeurs par défaut sûres, des transactions et des fonctions Lua. |
| [`@std.sql`] | Tables déclarées en Lua, requêtes, relations, transactions et migrations. |

Utilisez [`@std.sqlite`] quand vous voulez du SQL tel quel. Utilisez [`@std.sql`] quand vous voulez décrire les tables une seule fois, en Lua.

## Voir aussi

- [Utiliser une base de données](../guides/database.md) : les modules de base de données en pratique.
