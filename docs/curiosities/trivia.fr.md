---
title: Petits faits
order: 50
---

# Petits faits

Ces faits sont petits, et chacun est vrai pour luna aujourd'hui. Ils sont réunis ici pour que vous puissiez les retrouver quand vous en avez besoin.

## La version

`luna --version` affiche `luna 0.1.0 creciente (3f9c2a1)` : la version visée, `creciente` (croissante, comme la lune) pour un build d'un commit qui n'est pas une release, et le commit. Une release affiche seulement `luna 0.1.0 (3f9c2a1)`. `luna version` affiche la même ligne et `luna version --verbose` tous les champs : le commit, les versions de Lua et de LLVM, la cible et l'API du backend (l'interface entre les deux couches de luna).

## Noms des outils

Un lien symbolique nommé `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` ou `readelf` fait agir luna comme cet outil. Le lien suffit. Luna trouve ses propres fichiers depuis son emplacement réel, donc le lien peut se trouver dans n'importe quel dossier :

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Complétion du shell

`luna completion bash`, `luna completion zsh` et `luna completion fish` affichent un script de complétion pour chaque shell. Écrivez-le à l'endroit où votre shell cherche les complétions, et le shell complétera les commandes et les options de luna.

## Langues

L'aide et les messages de luna suivent la variable `LUNA_LANG`. La valeur `es` donne l'espagnol, et `fr`, `it`, `pt`, `ro` et `ca` sont aussi disponibles. La ligne de version n'est pas traduite :

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Les explications acceptent les noms et les codes

`luna --explain` accepte un code d'erreur, comme `E0201`, et il accepte aussi le nom du code, comme `call-nil`. Les deux donnent la même explication.

## Les arguments d'un script

Dans un script, `arg[0]` est le nom que vous avez tapé, et `arg[1]` et les suivants sont les arguments. Les mêmes valeurs passent par `...` dans le bloc principal. Un script lancé par `luna run digest.lua access.log` voit `digest.lua` comme `arg[0]` et `access.log` comme `arg[1]`.

## Les exemples dans les commentaires sont des tests

`luna test` exécute aussi les exemples des commentaires de documentation de vos modules. Un commentaire qui montre `greet.hello("Luna") --> "Hello, Luna!"` est vérifié à chaque exécution. [Votre premier projet](../start/project.md) montre l'un d'eux comme test réussi.

## Des noms de Lua 5.1 qui existent encore

`unpack` est une fonction globale dans luna, comme dans Lua 5.1, et `table.unpack` n'existe pas. Les fonctions obsolètes `table.getn` et `math.mod` existent encore. Dans votre code, écrivez `#` à la place de `table.getn`, et `math.fmod` à la place de `math.mod`.

## L'exécutable est volumineux, volontairement

Le fichier `luna` fait environ 257 MiB, parce que le compilateur est à l'intérieur. [Un seul binaire](../concepts/binary.md) explique ce choix.

Voir aussi : [Pièges de Lua 5.1](../tour/gotchas.md) pour les différences les plus importantes.
