---
title: Construire un vrai programme
order: 30
---

# Construire un vrai programme

Chaque projet de cette section est un programme complet. Chacun combine plusieurs modules standard, teste son code et construit un binaire.

1. [Une commande todo](todo.md) garde une liste dans un fichier. Elle utilise [`@std.cli`], [`@std.fs`] et [`@std.json`], et elle a un test pour le stockage.
2. [Un raccourcisseur de liens](shortener.md) est un serveur web avec une base de données. Il utilise [`@std.http`] et [`@std.sql`]. Ses tests tournent sans réseau, et il se construit pour un serveur arm64.
3. [Un résumé de journal](digest.md) est un script qui lit un journal d'accès web et écrit un rapport. Il utilise [`@std.regex`], [`@std.datetime`], [`@std.csv`] et [`@std.template`], et il n'a pas besoin de projet.

Terminez d'abord [Votre premier projet](../start/project.md). Les projets utilisent `luna init`, `luna run`, `luna test` et `luna build` sans les expliquer.
