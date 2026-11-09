---
title: Créer des programmes
order: 110
---

# Créer des programmes

Ces modules vous aident à créer des programmes complets : leurs lignes de commande, leur sortie, leurs traductions, leurs tests, leurs benchmarks et leurs fichiers.

| Module | À quoi il sert |
|---|---|
| [`@std.cli`] | Programmes en ligne de commande avec options, commandes, aide et invites. |
| [`@std.log`] | Journaux avec niveaux et champs, en texte ou en JSON. |
| [`@std.color`] | Couleurs et styles pour la sortie du terminal. |
| [`@std.tty`] | Terminaux : le curseur, la taille de l'écran et les touches qu'une personne appuie. |
| [`@std.i18n`] | Messages traduits, avec les formes du pluriel de chaque langue. |
| [`@std.test`] | Tests avec groupes, cas, instantanés, espions et temps factice. |
| [`@std.bench`] | Benchmarks qui donnent le temps et le débit de chaque fonction. |
| [`@std.embed`] | Fichiers que `luna build` place dans un binaire. |
| [`@std.cc`] | Lancer les compilateurs C et C++ de luna depuis un script sous `luna run`. |

## Voir aussi

- [Écrire une application en ligne de commande](../guides/commands.md) : `@std.cli` en pratique.
- [Organiser et filtrer les tests](../guides/tests.md) : `@std.test` en pratique.
- [Traduire un programme](../guides/translate.md) : `@std.i18n` en pratique.
