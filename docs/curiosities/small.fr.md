---
title: Pourquoi hello world est petit
order: 20
---

# Pourquoi hello world est petit

Un programme qui affiche une seule ligne devient un binaire d'environ 266 KB. Ce fichier tourne sur n'importe quelle machine x86_64 Linux, sans rien d'autre d'installé. Cette page montre où vont les octets. [Exécuter et construire](../concepts/runtime.md) explique la conception qui le rend possible.

## Les tailles

Le projet de [Votre premier projet](../start/project.md) se construit avec ces tailles :

| Mode | Octets |
|---|---|
| `-O speed` (par défaut) | 272,152 |
| `-O size` | 235,192 |
| `-O debug` | 1,174,992 |

`-O size` économise 36,960 octets. `-O debug` garde le code que les deux autres modes suppriment, ainsi que les informations de débogage.

## Où vont les octets

`luna readelf -S` liste les sections d'un binaire. Filtrez-le pour les deux plus grandes :

```sh
luna readelf -S dist/hello | grep -E "\.rodata|\.text"
```

```text
  [ 2] .rodata           PROGBITS        0000000000200260 000260 00867c 00 AMS  0   0 32
  [ 5] .text             PROGBITS        000000000020fdc0 00edc0 03239b 00  AX  0   0 64
```

La colonne `Size` donne la taille en hexadécimal. `03239b` correspond à 205,723 octets de code, et `00867c` à 34,428 octets de données en lecture seule.

Le code est la machine virtuelle Lua, et les fonctions C qu'elle appelle : formatage des chaînes, allocation mémoire, et les parties de la bibliothèque C qu'utilise Lua. Votre programme ajoute seulement son bytecode, qui est petit. La plus grande partie du binaire est identique pour chaque programme Lua.

## Pourquoi rien d'autre ne s'y trouve

Quatre choix gardent le binaire petit :

- **La liaison statique.** Le binaire contient sa bibliothèque C. Il n'a besoin ni de chargeur dynamique ni de bibliothèque partagée, donc le fichier ELF n'a pas d'entrée d'interpréteur. Vous pouvez le vérifier avec `luna readelf -l dist/hello`, qui ne liste aucun en-tête `INTERP`.
- **Le bytecode.** Le programme est compilé avant la construction, et le binaire ne contient que le bytecode, pas un analyseur.
- **Seulement les modules standard que le programme requiert.** Un programme sans `require` d'un module standard n'en reçoit aucun.
- **Optimisation de taille sur demande.** `-O size` rend le code plus petit, au prix d'une certaine vitesse.

## Où la taille augmente

Chaque module standard qu'utilise un programme ajoute son code. Le [raccourcisseur de liens](../projects/shortener.md) utilise HTTP, une base de données et un générateur aléatoire, et son binaire fait 4.4 MB. La différence vient des modules, et non du programme.

Voir aussi : [Un seul binaire](../concepts/binary.md) pour ce que contient l'exécutable `luna` lui-même.
