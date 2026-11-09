---
title: Relancer à chaque sauvegarde
order: 10
---

# Relancer à chaque sauvegarde

`luna run --watch` relance un script quand un fichier chargé par le script change. `luna test --watch` relance de la même façon les fichiers de test concernés. Utilisez-les pendant que vous modifiez le code, pour que la sortie corresponde toujours aux fichiers sur le disque.

## Relancer un script

Lancez le script avec `--watch` :

```sh
luna run --watch app.lua
```

Luna exécute le script, puis attend. Quand vous sauvegardez un fichier que le script a chargé, luna relance le script. Appuyez sur `Ctrl-C` pour arrêter la surveillance. Voici une session après une sauvegarde qui modifie `app.lua` :

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

Si le script échoue, luna affiche l'erreur et continue de surveiller. Sauvegardez la correction, et luna relance le script.

## Lancer l'entrée du projet

Dans un projet, omettez le fichier. Luna lance l'entrée de `[build] entry`, qui vaut `src/main.lua` par défaut :

```sh
luna run --watch
```

Luna relance aussi le script quand `Luna.toml` change.

## Effacer l'écran avant chaque exécution

Ajoutez `--clear` pour que chaque exécution commence sur un écran vide :

```sh
luna run --watch --clear
```

## Lancer les tests à chaque sauvegarde

`luna test --watch` exécute les fichiers de test une fois. Ensuite, il ne relance que les fichiers de test qui chargent un fichier modifié, ainsi que les fichiers de test ajoutés :

```sh
luna test --watch
```

Ajoutez `--clear` de la même façon : `luna test --watch --clear`.

## Ce qui peut mal tourner

- Une modification d'un fichier que le script ne charge pas ne le relance pas. Luna surveille les modules Lua que le script charge avec `require`, et les fichiers que lit [`@std.embed`]. Un fichier que le script ouvre avec [`@std.fs`] n'est pas surveillé.
- Un fichier de test qui ne charge pas un fichier modifié ne se relance pas.

## Voir aussi

- [Organiser et filtrer les tests](tests.md) : les options de `luna test`.
- [Lire, écrire et surveiller des fichiers](files.md) : surveiller un dossier depuis votre propre code.
