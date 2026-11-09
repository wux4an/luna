---
title: Questions
order: 10
---

# Questions

## Qu'est-ce que luna ?

Luna est un runtime et des outils Lua 5.1 dans un seul exécutable statique. `luna run` exécute un script Lua. `luna build` transforme un programme en binaire statique qui tourne seul, sans rien d'autre d'installé.

## Faut-il installer Lua d'abord ?

Non. L'exécutable `luna` contient Lua 5.1.5, ses bibliothèques standard et les modules de @std. `luna build` place le même runtime dans chaque binaire qu'il produit.

## Faut-il un compilateur C ?

Non. Luna contient Clang, LLVM et LLD. Il n'exécute jamais un outil de votre système. `luna cc` et `luna c++` sont des compilateurs complets intégrés à `luna`.

## Puis-je télécharger une version ?

Pas encore. Luna n'a pas de versions précompilées. Construisez-le à partir des sources avec xmake et Docker, comme le décrit le README du dépôt.

## Pour quels systèmes luna peut-il construire ?

Luna construit des binaires Linux qui utilisent la bibliothèque C musl, pour `linux/amd64`, `linux/arm64` et `linux/rv64`. Windows, macOS et WebAssembly sont prévus, mais non disponibles. Voir [Cibles et modes d'optimisation](../reference/targets.md).

## Quelle est la taille d'un binaire ?

Un programme qui appelle `print` fait 271,672 octets avec le `-O speed` par défaut, soit environ 265 KiB. Cette version de luna l'a mesuré sur `linux/amd64`. Avec `-O size`, il fait environ 230 KiB. Voir [Réduire la taille d'un binaire](../guides/size.md).

## Luna est-il stable ?

Non. Luna est en pré-alpha. Les commandes, les options et la sortie peuvent changer d'une version à l'autre. Les fonctions que le README marque comme faites fonctionnent et ont des tests.

## Luna exécute-t-il mon code Lua 5.1 ?

Oui. Luna exécute Lua 5.1.5, donc le code écrit pour Lua 5.1 tourne dans `luna run` et dans les binaires. Lua 5.1 n'a ni opérateurs binaires ni entiers 64 bits. [`@std.bit`] et [`@std.int64`] les fournissent.

## Luna a-t-il un gestionnaire de paquets ?

Non. `luna add` et `luna tidy` ne sont pas encore implémentés. Les modules propres à un projet sont des fichiers Lua du projet. La bibliothèque standard, @std, est intégrée.

## Où luna garde-t-il son cache ?

Luna utilise `LUNA_CACHE_DIR` quand il est défini. Sinon, il utilise `$XDG_CACHE_HOME/luna`, puis `$HOME/.cache/luna`. Voir [Variables d'environnement](../reference/environment.md).

## Où trouver le sens d'un message ?

Lancez `luna --explain` avec le code du message, par exemple `luna --explain E0299`. Voir [Codes d'erreur et de lint](../reference/codes.md).
