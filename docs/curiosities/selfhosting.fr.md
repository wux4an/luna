---
title: luna se construit lui-même
order: 10
---

# luna se construit lui-même

Luna est écrit en Lua et en C, et il contient un compilateur C et C++. Luna peut donc se construire lui-même. Cette page explique comment fonctionne la chaîne, et pourquoi luna la vérifie à chaque bootstrap.

## Trois générations

Le premier luna a besoin d'un compilateur, et luna ne peut pas se compiler avant d'exister. La chaîne commence donc à l'extérieur, et chaque génération construit la suivante.

1. **La génération 0** est construite dans un conteneur Docker avec Alpine Linux. Le conteneur construit l'éditeur de liens LLD et les parties du backend que luna lie. Il construit ensuite un `luna` réduit au seul compilateur, sans Lua dedans. C'est la seule étape qui utilise un compilateur que luna lui-même n'a pas construit.
2. **La génération 1** est construite par xmake. Elle compile tout luna, le code Lua et les modules `@std`, avec la génération 0. Le résultat est `./luna`, l'exécutable que vous utilisez.
3. **Les générations 2 et 3** sont construites par luna. `./luna` construit la génération 2 à partir des mêmes sources, et la génération 2 construit la génération 3.

## La vérification du bootstrap

`xmake bootstrap` lance les étapes deux et trois sans Docker et sans aucun outil de votre système. Il construit la génération 2 à partir de `./luna`, puis la génération 3 à partir de la génération 2. Il compare les deux fichiers avec leurs empreintes SHA-256 :

- S'ils diffèrent, la construction échoue avec `self-hosting NOT reproducible: gen 2 != gen 3`.
- S'ils sont identiques, elle affiche `fixed point: gen 2 == gen 3 byte for byte`. Puis elle lance les tests rapides avec la génération 3, pour que les tests vérifient le compilateur que la chaîne a produit.

Le nom *point fixe* vient des mathématiques. Un compilateur est à un point fixe quand sa compilation de lui-même redonne le même compilateur.

## Pourquoi la vérification compte

Si le compilateur contenait un bogue qui modifie sa propre sortie, les générations 2 et 3 différeraient, et la vérification le détecterait. Quand elles sont identiques, la chaîne montre deux choses. Luna peut se construire sans rien de l'extérieur, et sa sortie ne dépend que de ses sources et de ses options.

## L'alternative

Luna pourrait livrer un compilateur déjà construit et construire à partir de lui. Ce serait plus rapide, mais le premier compilateur serait un fichier que personne ne peut vérifier. Luna construit plutôt la génération 0 à partir de sources figées, donc chaque version de la chaîne est une version que vous pouvez reconstruire.

Voir aussi : [Un compilateur C à l'intérieur](compiler.md) pour ce que contient le compilateur, et [Un seul binaire](../concepts/binary.md) pour la raison de la taille du binaire.
