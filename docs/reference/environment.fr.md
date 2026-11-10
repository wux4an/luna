---
title: Variables d'environnement
order: 30
---

# Variables d'environnement

Luna lit les variables ci-dessous. Aucune n'est obligatoire. Chaque ligne indique les commandes qui la lisent.

## Cache

| Variable | Utilisée par | Signification |
|---|---|---|
| `LUNA_CACHE_DIR` | `luna build`, et les commandes qui lancent LuaLS | Le dossier du cache. Elle passe en premier. |
| `XDG_CACHE_HOME` | la même chose | La base du cache : le cache est `$XDG_CACHE_HOME/luna`. Utilisée quand `LUNA_CACHE_DIR` n'est pas définie. |
| `HOME` | la même chose | La base du cache : le cache est `$HOME/.cache/luna`. Utilisée quand aucune des deux précédentes n'est définie. |
| `LUNA_OFFLINE` | `luna add`, `tidy`, `run`, `test` et `build` | Non vide et pas `0` : n'utilise jamais le réseau. Un fichier fixé absent du cache est l'erreur `E1207`. |

Le cache garde le runtime Lua compilé et les modules @std compilés que `luna build` réutilise. Il garde aussi les fichiers dont LuaLS a besoin pour `luna lint`, `luna fmt`, `luna doc` et `luna lsp`. Quand aucune des trois variables n'est définie, ces commandes s'arrêtent avec un message qui nomme `LUNA_CACHE_DIR` et `HOME`.

## Langue

| Variable | Utilisée par | Signification |
|---|---|---|
| `LUNA_LANG` | toutes les commandes | La langue des messages et de l'aide : `en`, `es`, `pt`, `fr`, `it`, `ro` ou `ca`. |
| `LC_ALL`, `LC_MESSAGES`, `LANG` | toutes les commandes | La langue quand `LUNA_LANG` n'est pas définie. La première définie et non vide décide. |

Par exemple, `LUNA_LANG=es luna --help` affiche l'aide en espagnol. Le code n'est pas traduit : les noms des commandes, des options et des codes d'erreur sont les mêmes dans toutes les langues.

## Contrôles

| Variable | Utilisée par | Signification |
|---|---|---|
| `LUNA_LINT` | `luna build`, `luna run`, `luna test` | `off`, `0`, `false` ou `no` désactive les contrôles du linter dans ces commandes : le refus d'une compilation, et l'aide après un échec. `luna lint` tourne toujours. |

## Journaux

| Variable | Utilisée par | Signification |
|---|---|---|
| `LUNA_LOG` | [`@std.log`] | Le niveau le plus bas, et les niveaux des modules nommés : `LUNA_LOG=debug,db=warn`. Les niveaux sont `trace`, `debug`, `info`, `warn`, `error` et `off`. |
| `LUNA_LOG_FORMAT` | [`@std.log`] | `text` (par défaut) ou `json`. |

Ces variables l'emportent sur les options que le programme passe à [`@std.log`]. Un programme ne peut les définir que pour lui-même, ainsi la personne qui le lance voit toujours davantage.

## Couleurs du terminal

| Variable | Signification |
|---|---|
| `NO_COLOR` | Non vide : aucune couleur. Voir [no-color.org](https://no-color.org). |
| `FORCE_COLOR` | Non vide : des couleurs même quand la sortie n'est pas un terminal. `0` à `3` choisissent la profondeur : aucune, 16, 256 ou 16 millions de couleurs. |
| `COLORTERM` | `truecolor` ou `24bit` : 16 millions de couleurs. |
| `TERM` | `*-256color` donne 256 couleurs. `dumb` n'en donne aucune. |
| `COLORFGBG` | La couleur de fond, quand le terminal ne la signale pas. |
| `COLUMNS` | La largeur de l'aide, quand la sortie n'est pas un terminal. |

## Compiler luna

| Variable | Utilisée par | Signification |
|---|---|---|
| `LUNA_JOBS` | `xmake` | Le nombre de tâches parallèles dans le conteneur Docker qui compile luna. La valeur par défaut est `2`. |

## Définies par luna

Luna définit `LUNA_TRACE` pour son mode `--watch`, et la retire avant de lancer un programme. Ne la définissez pas vous-même.

## Non lues par luna

Luna ne lance jamais un programme trouvé dans `PATH`. `luna build`, `luna lint` et `luna fmt` utilisent les outils fournis avec luna. Un programme peut trouver et lancer des programmes dans `PATH` avec [`@std.process`].

## Voir aussi

- [La commande luna](cli.md) : les options de chaque commande.
- [Luna.toml](toml.md) : les réglages qu'un projet garde dans son propre fichier.
