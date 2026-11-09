---
title: Configurer le linter
order: 40
---

# Configurer le linter

`luna lint` vérifie le code Lua : bogues, erreurs et style. Chaque constat a un code, un nom, un groupe et un niveau. Le niveau dit si le constat est une erreur, un avis ou s'il reste silencieux. Ce guide montre comment lire les constats, changer leurs niveaux et corriger ce que luna sait corriger.

## Lancer le linter

Lancez `luna lint` dans un projet (un dossier avec un `Luna.toml`, ou à l'intérieur) pour vérifier ses fichiers. En dehors d'un projet, `luna lint` sans chemins échoue avec l'erreur `E0612` ; indiquez alors les fichiers ou les dossiers à vérifier. Donnez un chemin pour ne vérifier que ce fichier ou ce dossier :

```sh
luna lint
luna lint src/typo.lua
```

Ce fichier contient un champ mal écrit, `raed` au lieu de `read` :

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

La sortie par défaut montre le code, la ligne du source et une note avec le nom et le groupe :

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

L'option `--format short` affiche une ligne par constat. Elle est utile dans les éditeurs et dans les scripts :

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Utilisez `luna --explain` avec le code ou le nom pour lire ce que signifie le lint et comment le corriger. Par exemple, `luna --explain L1002` et `luna --explain undefined-field` expliquent le même lint.

## Changer le niveau pour une seule exécution

Chaque option prend un code, un nom ou un groupe :

- `-A` (allow) fait taire le lint.
- `-W` (warn) le signale comme un avis.
- `-D` (deny) en fait une erreur.

`-D warnings` transforme chaque avis en erreur. Utilisez-la en intégration continue pour qu'un avis fasse échouer la compilation. Ce fichier contient une variable locale inutilisée :

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Le même fichier avec `-A unused-local` ne donne aucune sortie :

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Le code de sortie de `luna lint` vaut `1` quand il y a une erreur, et `0` sinon. Les avis ne changent pas le code de sortie, sauf si `-D` les transforme en erreurs. La sortie par défaut du même fichier montre l'avis :

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Régler les niveaux dans Luna.toml

Réglez les niveaux d'un projet dans `[lint.levels]`. Une clé est un code, un nom ou un groupe, et sa valeur vaut `"allow"`, `"warn"` ou `"deny"` :

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

Les options de la ligne de commande l'emportent sur `Luna.toml`. Les groupes et leurs niveaux par défaut figurent dans [Codes d'erreur et de lint](../reference/codes.md).

## Faire taire une ligne

Quand un constat est juste pour une ligne, faites-le taire avec un commentaire au-dessus de la ligne. Mettez le nom du lint après les deux-points :

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

Avec le commentaire, `luna lint` ne signale rien pour ce fichier :

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Corriger ce que luna peut corriger

`luna lint --fix` applique les corrections sûres. Il signale ensuite ce qui reste. Par exemple, il retire `= nil` d'une variable locale qui démarre sans valeur, et il transforme `not (x == 2)` en `x ~= 2`. Avant la correction, le fichier était :

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Après la correction, le fichier devient :

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Arrêter une compilation sur une erreur

`luna build` lance le linter avant de compiler un programme. Un constat au niveau `deny` arrête la compilation, et celle-ci le signale avec le code `E0412` :

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Corrigez le constat, ou compilez avec `--no-lint` si vous devez tout de même compiler le programme. Il en va de même pour `luna run` et `luna test` : après un échec, ils affichent la ligne d'aide du linter, et `--no-lint` la désactive.

## Ignorer des fichiers

Ajoutez des motifs glob à `exclude` dans `[lint]` pour ignorer des fichiers et des dossiers. Les motifs sont relatifs au projet :

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` liste les noms globaux que le projet définit. Le linter ne les signale pas comme non définis.

## Ce qui peut mal tourner

- `luna lint` ne signale rien pour un fichier qui a un problème : vérifiez que le fichier est dans les chemins que vous donnez, et que `exclude` ne le filtre pas.
- Le linter a besoin d'un dossier de cache. Sans `HOME`, `LUNA_CACHE_DIR` ou `XDG_CACHE_HOME`, il s'arrête avec une erreur. Voir [Variables d'environnement](../reference/environment.md).
- `LUNA_LINT=off` désactive les vérifications de `luna build`, `luna run` et `luna test`. `luna lint` continue de fonctionner.

## Voir aussi

- [Codes d'erreur et de lint](../reference/codes.md) : les groupes, les codes et leurs niveaux.
- [Luna.toml](../reference/toml.md) : la table `[lint]`.
- [Formater le code](format.md) : la mise en page du code, que le linter vérifie aussi.
