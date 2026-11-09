---
title: Organiser et filtrer les tests
order: 20
---

# Organiser et filtrer les tests

`luna test` trouve les fichiers de test d'un projet, exécute chacun dans son propre processus et affiche les résultats. Ce guide montre comment nommer les fichiers, regrouper les tests, en lancer certains et fixer les limites.

## Nommer les fichiers de test

Nommez un fichier de test `test_*.lua` ou `*_test.lua`. Dans un dossier, `luna test` trouve ces fichiers à n'importe quelle profondeur, sauf dans les dossiers cachés. Dans un projet, il cherche par défaut dans `tests` et `src`. La clé `[test] paths` de `Luna.toml` change cette liste.

Un fichier que vous donnez sur la ligne de commande s'exécute, quel que soit son nom :

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Écrire un test

Un fichier de test charge [`@std.test`] et appelle `test` avec un nom et une fonction. Dans la fonction, `test.eq` compare deux valeurs, en profondeur. Il échoue quand elles diffèrent.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Exécuter le fichier affiche une ligne pour chaque test :

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Grouper les tests avec describe

[`test.describe`] regroupe des tests sous un nom. Le nom de chaque test devient `groupe > test`, et le filtre utilise ce nom complet. Un groupe peut contenir des groupes. [`test.before_each`] exécute sa fonction avant chaque test du groupe, et [`test.after_each`] en exécute une après chacun.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
  local name
  test.before_each(function() name = "Luna" end)

  test("says hello", function()
    test.eq(greet.hello(name), "Hello, Luna!")
  end)
end)
```

## Lancer un test pour chaque cas

[`test.each`] crée un test pour chaque cas d'une liste. Un cas est une table. Son champ `name` nomme le test. Sans nom, le test s'appelle `case 1`, `case 2`, et ainsi de suite.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.each({
  { name = "Ada", want = "Hello, Ada!" },
  { name = "Bo", want = "Hello, Bo!" },
}, function(case)
  test.eq(greet.hello(case.name), case.want)
end)
```

## Ignorer un test ou le marquer à faire

[`test.skip`] garde un test dans le fichier sans l'exécuter. [`test.todo`] nomme un test que vous devez encore écrire. Les deux sont signalés, et aucun ne fait échouer l'exécution. [`test.only`] n'exécute que les tests marqués, et il ignore les autres du fichier. Retirez `only` avant de faire un commit.

```text
tests/features_test.lua (0.08 s)
  ✓ greet > says hello
  ✓ greet > Ada
  ✓ greet > Bo
  - greet > needs a terminal (skipped)
  - greet > greets in Spanish (todo)
  ✗ errors > raises on a number
      tests/features_test.lua:21: expected an error

failures:
  tests/features_test.lua › errors > raises on a number
      tests/features_test.lua:21: expected an error
      = help: found by the linter: L1003 param-type-mismatch: Cannot assign `integer` to parameter `string`.
  = note: `luna --explain E0801`

4 test(s) in 1 file(s): 3 passed, 1 failed, 1 skipped, 1 todo (5.3 s)
```

Le test qui échoue dans cette sortie est `errors > raises on a number`. Sa fonction ne lève pas d'erreur, donc [`test.raises`] échoue. Le linter ajoute sa ligne `help:` parce que l'appel passe un nombre là où la fonction attend une chaîne. Le code de sortie de l'exécution vaut `1`.

## Lancer les tests dont le nom correspond

`--filter` prend un motif Lua. luna n'exécute que les tests dont le nom complet correspond. Dans un motif, échappez les caractères `-`, `.` et `(` avec `%`.

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Exécuter les fichiers en parallèle et fixer une limite de temps

`-j` définit le nombre de fichiers exécutés en même temps. `--timeout` définit le nombre de secondes qu'un fichier peut prendre. Un fichier qui dure plus longtemps est arrêté, et il échoue.

```sh
luna test -j 4 --timeout 10
```

Sans ces options, luna utilise les réglages `[test]` de `Luna.toml`. Les valeurs par défaut sont un fichier par cœur et 60 secondes. Voir [Luna.toml](../reference/toml.md).

## Comparer une valeur avec un instantané

[`test.snapshot`] compare une valeur avec le texte qu'une exécution précédente a enregistré. La première exécution écrit l'instantané à côté du fichier de test, dans `__snapshots__`. Quand la sortie change volontairement, lancez `luna test --update-snapshots` pour écrire le texte modifié.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Vérifier les exemples de la documentation

Les exemples des commentaires de documentation et des guides s'exécutent aussi comme des tests. Dans la sortie ci-dessus, `src/greet.lua` exécute `doc: greet.hello (block 1)`. Voir [Documenter votre code](document.md).

## Ce qui peut mal tourner

Chaque problème a un code. Lancez `luna --explain` avec le code pour le texte complet.

| Code | Signification | Que faire |
|---|---|---|
| `E0801` | Un test a échoué : une assertion n'était pas vraie, ou le test a levé une erreur. | Lisez la valeur attendue et la valeur obtenue dans le message. |
| `E0802` | Le processus d'un fichier s'est terminé avec une erreur ou un signal. | Lancez le fichier seul avec `luna test <fichier>` et lisez l'erreur. |
| `E0803` | Un fichier a dépassé sa limite de temps. | Augmentez `--timeout`, ou accélérez le test lent. |
| `E0804` | Un fichier s'est terminé avant d'envoyer ses résultats, par exemple après `os.exit`. | Retirez l'appel à `os.exit` du test. |

Sans fichier qui correspond au motif, `luna test` affiche `no tests found` et se termine avec `0`. Voir [Dépannage](../help/troubleshooting.md).

## Voir aussi

- [Mesurer le code](bench.md) : les benchmarks des fichiers `*_bench.lua`.
- [`@std.test`] : chaque fonction du module de test.
