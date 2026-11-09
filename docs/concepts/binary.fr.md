---
title: Un seul binaire
order: 10
---

# Un seul binaire

Luna est un seul exécutable. Il contient la machine virtuelle Lua 5.1, la bibliothèque standard, la ligne de commande et un compilateur C et C++ complet. Le compilateur est Clang, avec LLVM pour la génération de code et LLD pour l'édition de liens. Le fichier fait environ 257 MiB, et la plus grande partie correspond au compilateur.

Luna est construit en deux couches. La couche avant est en C et en Lua : la machine virtuelle, les modules `@std` et les commandes. La couche arrière est en C++ : le compilateur, construit une seule fois à partir de sources figées. Les deux couches communiquent par une petite interface C qui transmet de simples listes d'arguments. Aucun type C++ ne traverse cette interface.

## Pourquoi aucun outil de l'hôte

Luna n'exécute jamais un programme installé sur votre machine. Il n'a pas besoin de `cc`, `ld`, `ar` ni d'un `PATH`. Vous pouvez le vérifier en lançant le compilateur avec un environnement vide :

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

Le compilateur intégré à luna organise son travail comme le fait Clang. Chaque étape de compilation relance luna, dans un mode qui compile un seul fichier. L'étape d'édition de liens utilise LLD, qui est également intégré à luna. Le compilateur n'exécute aucun autre programme.

L'alternative habituelle consiste à laisser le pilote du compilateur appeler le `cc`, le `ld` et le `ar` du système. Cette conception donne un petit exécutable, et elle utilise les outils que vous avez déjà. Elle signifie aussi que le résultat dépend de ce qui est installé, et que chaque machine doit avoir les bonnes versions avant que quoi que ce soit se construise. Luna a choisi l'autre voie. Les mêmes sources donnent les mêmes octets, quel que soit le chemin du projet ou le dossier depuis lequel vous construisez.

## Le coût

L'exécutable est volumineux. Vous le construisez une fois, à partir des sources, avec xmake et Docker. Ensuite, il n'a besoin de rien d'autre pour fonctionner : gardez-le avec son dossier `lib/` et il marche. La première construction d'un programme pour une cible peut prendre plusieurs minutes, car luna compile pour cette cible chaque module standard que le programme utilise. Les constructions suivantes réutilisent le cache.

## Les parties du binaire

- **La machine virtuelle et les commandes.** La commande `luna` est un programme Lua construit sur `@std.cli`. Son aide et ses erreurs suivent donc celles de la bibliothèque standard.
- **Le compilateur.** `luna cc` et `luna c++` acceptent les options de Clang. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` et `readelf` sont les outils LLVM, avec les mêmes arguments.
- **Les données.** Les bundles de cibles, avec la bibliothèque C et les en-têtes de chaque cible, sont des fichiers à côté de l'exécutable, dans `lib/luna/`. Luna les trouve à partir de son propre emplacement, donc un lien symbolique vers `luna` fonctionne aussi.

Voir aussi : [Exécuter et construire](runtime.md) pour savoir comment votre programme devient un binaire, et [Un compilateur C à l'intérieur](../curiosities/compiler.md) pour le compilateur.
