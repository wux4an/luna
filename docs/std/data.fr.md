---
title: Tables et itération
order: 40
---

# Tables et itération

Ces modules travaillent avec les valeurs qu'un programme garde : tables, séquences, itérateurs, nombres et identifiants.

| Module | À quoi il sert |
|---|---|
| [`@std.tablex`] | Outils pour les tables : copier, fusionner, filtrer, chercher, compter et comparer. |
| [`@std.iter`] | Itérateurs sur des intervalles, des chaînes, des tables et des listes, et leurs enchaînements. |
| [`@std.collections`] | Tables associatives ordonnées, ensembles, files, tas, compteurs et un cache LRU. |
| [`@std.class`] | Classes avec héritage, et vérifications de la classe d'un objet. |
| [`@std.math`] | Mathématiques au-delà de la bibliothèque math de Lua : bornage, interpolation et fonctions entières. |
| [`@std.random`] | Nombres aléatoires : un générateur initialisé pour les tests, et un générateur sûr pour les secrets. |
| [`@std.uuid`] | UUID, ULID et identifiants ordonnés dans le temps. |

Utilisez [`tablex.copy`] pour copier d'abord une table, afin qu'une fonction modifie sa propre copie et non la table de l'appelant.

## Voir aussi

- [Organiser et filtrer les tests](../guides/tests.md) : tables de cas dans les tests.
- [Hacher des mots de passe et chiffrer des données](../guides/secrets.md) : des valeurs aléatoires qu'un attaquant ne peut pas deviner.
