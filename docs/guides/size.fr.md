---
title: Réduire la taille d'un binaire
order: 90
---

# Réduire la taille d'un binaire

Un binaire contient le runtime Lua, les modules que le programme charge et les modules de `@std` qu'il requiert. Ce guide montre comment réduire la taille du binaire, et ce qui le grossit.

## Optimiser pour la taille

Passez `-O size` à `luna build`. Il optimise le code C pour la taille et retire le code que le binaire n'utilise pas :

```sh
luna build app.lua -O size
```

La valeur par défaut, `-O speed`, produit un binaire plus rapide et un peu plus gros. `-O debug` garde tout, et c'est le plus gros. Voir [Cibles et modes d'optimisation](../reference/targets.md).

## Comparer les tailles

Ces tailles viennent de cette version de luna, compilée pour `linux/amd64`. Un programme qui affiche une ligne, et des programmes qui requièrent un module de `@std` :

| Programme | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271 672 octets | 234 712 octets |
| requiert `@std.json` | 308 312 octets | 266 296 octets |
| requiert `@std.markdown` | 783 672 octets | 694 808 octets |
| requiert `@std.regex` | 973 240 octets | 796 856 octets |

Les tailles changent d'une version de luna à l'autre. Mesurez votre propre programme avec `ls -l` après chaque compilation.

## Ne requérir que ce que vous utilisez

Luna ne lie un module de la bibliothèque standard que si le programme le requiert par un nom littéral, comme `require("@std.regex")`. Un module que le programme ne requiert jamais n'ajoute rien au binaire. Un module avec une grosse bibliothèque, comme [`@std.regex`] ou [`@std.markdown`], ajoute le plus. Si vous n'avez besoin que d'une fonction, pensez à un module qui contient moins de code.

## Retirer les informations de débogage

`-O speed` et `-O size` retirent les symboles et les fonctions inutilisées. Les numéros de ligne du code Lua restent, donc une trace d'appels nomme toujours les lignes. Utilisez `-O debug` seulement quand vous avez besoin des informations de débogage du code C.

## Ce qui peut mal tourner

- `-O size` ne produit pas un binaire plus rapide. Utilisez `-O speed` quand le programme fait un travail lourd, et mesurez les deux.
- Un module que le programme requiert par une variable n'est pas trouvé par `luna build`, donc il n'est pas lié. Utilisez un nom littéral dans `require`.

## Voir aussi

- [Cibles et modes d'optimisation](../reference/targets.md) : ce que change chaque mode.
- [Embarquer des fichiers dans le binaire](embed.md) : les fichiers qui entrent dans un binaire.
