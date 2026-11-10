---
title: Utiliser les bibliothèques des autres
order: 85
---

# Utiliser les bibliothèques des autres

Un projet peut utiliser une bibliothèque Lua d'un dépôt git. `luna add` la nomme une fois, `Luna.lock` la fixe à des octets exacts, et `luna run`, `luna test`, `luna build`, `luna lint` et `luna lsp` trouvent ses modules comme s'ils étaient les vôtres. Luna n'a pas besoin du programme git : il télécharge en HTTPS et compile le C avec son propre compilateur. Ce guide montre comment ajouter, mettre à jour et retirer une dépendance.

## Ajouter une dépendance

Nommez un dépôt git comme en Go, sans schéma :

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

Luna écrit l'exigence dans la table `[dependencies]` de `Luna.toml`, fixe les fichiers exacts dans `Luna.lock` (versionnez les deux) et garde une copie des modules dans `.luna/deps/`, que lit l'éditeur. Ensuite `require("json")` fonctionne.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Une exigence git `v0.1.2` accepte les tags compatibles plus récents (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` fixe un commit.

## Changer une version

`luna add nom@version` fixe une exigence, `@commit` fixe un commit et `@latest` met à jour. Rien d'autre ne bouge sans votre demande : une version de `Luna.lock` qui satisfait encore toutes les exigences est conservée.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Garder les fichiers fidèles au code

`luna tidy` lit les modules que votre code requiert. Il ajoute les dépendances de `Luna.toml` qui manquent dans `Luna.lock`, retire celles que rien ne requiert, télécharge les fichiers manquants et vérifie chaque arbre fixé avec son hash. `luna tidy --check` ne change rien et sort avec 1 si quelque chose changerait, pratique en CI.

```sh
luna tidy
luna tidy --check
```

Un module qu'aucune dépendance ne fournit est l'erreur `E1202`, et luna ne devine jamais d'où il vient : indiquez la source avec `luna add`.

## Du C dans une dépendance

Une dépendance peut apporter du code C avec son `build.lua`. Luna exécute ce script dans le bac à sable de construction quand votre projet se construit, s'exécute ou se teste, compile le C avec son propre compilateur pour chaque cible, et ne lie le module qu'aux programmes qui le requièrent. Ce que le script demande (télécharger avec `build.fetch`, lancer un programme) exige votre permission, demandée au nom de la dépendance ; `--allow-run=<programme>` ou `-A` sur `luna build`, `luna run` et `luna test` l'accorde. Voir [Exécuter du code avant la compilation](build-script.md).

## Hors ligne et sûr

`--offline`, ou `LUNA_OFFLINE=1`, ne touche jamais au réseau : un fichier absent du cache de luna est l'erreur `E1207`. Les téléchargements n'utilisent que HTTPS, et un hôte qui sert d'autres octets que ceux fixés par le lock est l'erreur `E1203`, jamais une mise à jour.

Le cache est privé à son utilisateur : luna fait confiance à la clé `deps.key` et aux arbres qu'il contient, ils doivent donc vous appartenir (une clé avec des droits de groupe ou des autres, un lien ou un dossier où tout le monde peut écrire est l'erreur `E1215`). Un cache restauré d'un job auquel vous ne faites pas confiance et partagé avec vos builds est une décision de lui faire confiance.

## Voir aussi

- [Configurer un projet](config.md) : les autres réglages de `Luna.toml`.
- [La commande luna](../reference/cli.md) : `luna add` et `luna tidy`.
- [Luna.toml](../reference/toml.md) : la table `[dependencies]`.
