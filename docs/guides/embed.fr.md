---
title: Intégrer des fichiers dans le binaire
order: 100
---

# Intégrer des fichiers dans le binaire

[`@std.embed`] met des fichiers dans un binaire. Un programme que `luna build` produit peut lire un schéma, un gabarit ou une page web depuis lui-même, pour que le binaire tourne sans autre fichier à côté. Ce guide intègre un fichier et un ensemble de fichiers, puis les lit.

Les exemples ci-dessous ont besoin de fichiers à côté du script. Leurs blocs ne tournent pas dans les tests : ils sont montrés tels qu'ils sont écrits.

## Intégrer un fichier

[`embed.file`] déclare un fichier et renvoie son contenu. Donnez-lui un chemin littéral, c'est-à-dire une chaîne écrite dans le code, pour que `luna build` trouve le fichier. Avec `schema.sql` à côté du script :

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Sous `luna run`, le fichier est lu sur le disque quand l'appel s'exécute. Dans un binaire, le fichier est dans le programme, et le disque n'est pas lu.

## Intégrer un ensemble de fichiers

[`embed.files`] déclare chaque fichier qui correspond à ses motifs. Il renvoie un système de fichiers en lecture seule, avec les fonctions `read`, `list`, `exists` et `size`. Les motifs suivent les règles de [`pattern.match`]. Avec les fichiers `static/index.html` et `static/style.css` à côté du script :

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Construire un binaire avec les fichiers

`luna build` trouve les appels de `embed.file` et `embed.files` dans le programme, et lit les fichiers à la compilation. Un binaire construit ainsi tourne partout, même après la suppression du dossier :

```sh
luna build app.lua -o app
```

Les arguments de `embed` doivent être des chaînes littérales. Un chemin construit à l'exécution, comme `embed.file(dir .. "/x.sql")`, n'est pas trouvé par `luna build`, et le binaire échoue quand l'appel s'exécute.

## Ce qui peut mal tourner

- Un motif sans fichier correspondant est une erreur. `luna build` la signale, et sous `luna run` l'appel lève une erreur.
- Le lint `embed-unresolved` (`L1052`) signale un appel que `luna build` ne peut pas résoudre, comme un chemin qui n'est pas littéral. Un lint de correction arrête la compilation tant que l'appel n'est pas corrigé.
- Un fichier modifié après la compilation n'est pas dans le binaire. Recompilez pour intégrer le texte modifié.

## Voir aussi

- [Rendre un binaire plus petit](size.md) : ce que chaque fichier ajoute au binaire.
- [Lire, écrire et surveiller des fichiers](files.md) : lire les fichiers à l'exécution, depuis le disque.
