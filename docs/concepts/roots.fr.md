---
title: Projets et racines
order: 30
---

# Projets et racines

Un projet est un dossier qui contient un fichier `Luna.toml`. Sa racine est le dossier le plus proche qui contient ce fichier, en remontant depuis le dossier du point d'entrée. Si aucun fichier de ce type n'existe au-dessus du point d'entrée, la racine est le dossier du point d'entrée lui-même.

La racine décide de trois choses : où luna cherche vos modules, quels réglages s'appliquent, et comment apparaissent les noms de fichiers dans les messages.

## Trouver la racine

Luna trouve la racine à partir du point d'entrée, et non à partir de votre dossier de travail. Ainsi, `luna run` donne le même résultat depuis la racine du projet et depuis n'importe quel dossier à l'intérieur. Dans un projet créé par `luna init`, le point d'entrée est `src/main.lua`. Voici une erreur dans `src/greet.lua`, lancée depuis la racine :

```sh
luna run
```

```text
error[E0299]: no name given
  --> src/greet.lua:4
   |
 4 |   error("no name given")
   |   ^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: `luna --explain E0299`
stack traceback:
	[C]: in function 'error'
	src/greet.lua:4: in function 'hello'
	src/main.lua:2: in main chunk
```

Lancez-le depuis `src` avec `cd src && luna run`, et le message nomme le même fichier : `src/greet.lua:4`.

## Trouver les modules

`luna run` cherche un module à deux endroits : le dossier du point d'entrée, et son dossier `lib/`. Un nom avec un point est un chemin de dossiers, donc `require("util.text")` charge `util/text.lua`. Les chemins de recherche viennent du point d'entrée, et non de votre dossier de travail.

`luna test` ajoute le dossier du point d'entrée au chemin de recherche de chaque fichier de test. C'est pourquoi un test dans `tests/` peut faire `require("greet")` et charger `src/greet.lua`.

## Pourquoi les noms de fichiers sont relatifs à la racine

Un message nomme un fichier comme `src/greet.lua`, relatif à la racine, et non par un chemin absolu. Deux choses en dépendent :

- Le même texte d'erreur apparaît depuis n'importe quel dossier. Votre éditeur, votre terminal et une tâche d'intégration continue voient le même message.
- `luna build` écrit les noms de fichiers dans le binaire. Comme les noms sont relatifs à la racine, deux copies d'un même projet dans des dossiers différents donnent les mêmes octets. [Un seul binaire](binary.md) explique pourquoi c'est important.

L'alternative est le chemin complet fourni par le système d'exploitation. Il est plus précis, mais il change selon le dossier où vit le projet.

## Réglages

Luna lit les réglages dans le `Luna.toml` de la racine. Chaque section de ce fichier a sa propre entrée dans la [référence](../reference/toml.md).

Voir aussi : [Votre premier projet](../start/project.md) pour les fichiers que `luna init` écrit.
