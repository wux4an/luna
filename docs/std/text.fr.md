---
title: Texte et octets
order: 30
---

# Texte et octets

Ces modules travaillent avec les caractères et les octets d'une chaîne. Un texte est une chaîne en UTF-8, et les octets sont des données binaires dans une chaîne. Lua 5.1 compte les octets, donc les modules ici comptent les caractères là où c'est important.

| Module | À quoi il sert |
|---|---|
| [`@std.text`] | Couper les espaces, découper, compléter, couper en lignes et changer la casse du texte. |
| [`@std.fmt`] | Formater pour les personnes les nombres, les tailles, les tableaux et les formes du pluriel. |
| [`@std.utf8`] | Texte UTF-8 : caractères, longueurs, casse, normalisation et largeur. |
| [`@std.encoding`] | Base64, base32, base58, hexadécimal, pourcentage et autres encodages d'octets. |
| [`@std.bytes`] | Données binaires : construire, lire, découper et empaqueter des octets. |
| [`@std.bit`] | Opérations sur les bits des entiers. |
| [`@std.int64`] | Entiers 64 bits, qu'un nombre Lua ne peut pas contenir exactement. |
| [`@std.pattern`] | Motifs glob de noms de fichiers comme `*.lua` et `**`. |
| [`@std.regex`] | Expressions régulières avec PCRE2 et son JIT. |
| [`@std.peg`] | Analyseurs construits à partir de règles, avec LPeg. |
| [`@std.shlex`] | Découper et joindre des lignes de commande comme les lit un shell. |
| [`@std.template`] | Modèles de texte et de HTML, avec une sortie échappée. |
| [`@std.url`] | URL analysées comme le fait le standard WHATWG, avec chaînes de requête. |
| [`@std.mime`] | Le type MIME d'un nom de fichier, et les extensions d'un type. |
| [`@std.semver`] | Versions sémantiques : analyser, comparer et trouver les intervalles correspondants. |

## Voir aussi

- [Analyser du texte](../guides/parsing.md) : choisir entre les outils qui se ressemblent.
- [Produire du texte et du HTML](../guides/templates.md) : les modèles en pratique.
