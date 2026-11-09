---
title: luna et les autres outils
order: 30
---

# luna et les autres outils

Cette page compare luna aux outils que l'on envisage le plus souvent pour le même travail. Chaque section indique ce que l'autre outil fait bien, quand luna est le meilleur choix, et quand il ne l'est pas.

## Lua standard et LuaRocks

Le Lua 5.1 standard est un petit interpréteur. LuaRocks installe les bibliothèques que d'autres ont publiées. Luna exécute Lua 5.1.5, donc le code écrit pour Lua standard tourne dans `luna run`. Luna ajoute les modules standard de `@std` pour les fichiers, les réseaux, les bases de données, le texte et plus encore. Il construit aussi des binaires, et il inclut un linter, un formateur et un outil de documentation.

Choisissez luna quand vous voulez un seul exécutable qui fait tout cela, et un binaire comme résultat. Choisissez Lua standard avec LuaRocks quand vous avez besoin d'une bibliothèque qui n'existe que dans LuaRocks. Luna n'a pas encore de gestionnaire de paquets : `luna add` n'est pas implémenté.

## LuaJIT

LuaJIT implémente Lua 5.1 avec un compilateur à la volée (just-in-time) et une interface de fonctions étrangères (FFI) pour appeler des bibliothèques C. Luna n'a pas de JIT. Il exécute l'interpréteur Lua 5.1 standard, et il n'a pas de FFI.

Choisissez LuaJIT quand un programme passe son temps dans des boucles numériques serrées, ou quand il appelle des bibliothèques C par la FFI. Choisissez luna quand vous voulez un seul binaire statique avec la bibliothèque standard, un compilateur et les autres outils de ce site.

## Deno et Bun

Deno et Bun exécutent JavaScript et TypeScript. Chacun a une grande bibliothèque standard et un écosystème de paquets, et chacun peut produire un seul exécutable à partir d'un programme.

Choisissez Deno ou Bun quand votre équipe écrit du JavaScript ou du TypeScript, ou quand vous avez besoin de paquets npm. Choisissez luna quand votre code est en Lua, ou quand vous voulez un binaire statique qui n'a pas besoin d'un compilateur sur l'hôte.

## Go

Go compile en binaires statiques. Il a des types statiques, une grande bibliothèque standard, et la concurrence intégrée au langage.

Choisissez Go quand un programme a besoin de types statiques, ou quand vous voulez un écosystème mature et une équipe qui connaît déjà Go. Choisissez luna quand le code est en Lua, quand les utilisateurs ou les opérateurs doivent modifier les scripts sans reconstruire, ou quand votre équipe connaît Lua.

## Quand ne pas utiliser luna

Utilisez un autre outil quand l'une de ces conditions est vraie :

- Vous avez besoin d'un binaire pour Windows, macOS ou WebAssembly. Luna ne les construit pas encore.
- Vous avez besoin d'une version stable. Luna est en pré-alpha, et ses commandes et sa sortie peuvent changer.
- Vous avez besoin d'une bibliothèque qui n'existe que dans LuaRocks ou seulement avec LuaJIT.

## Voir aussi

- [Questions](faq.md) : réponses courtes sur ce que luna est et ce qu'il n'est pas.
- [Cibles et modes d'optimisation](../reference/targets.md) : les cibles que luna construit aujourd'hui.
