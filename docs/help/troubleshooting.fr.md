---
title: Dépannage
order: 20
---

# Dépannage

Chaque section commence par le texte que luna affiche, copié d'une vraie exécution. Puis elle donne la cause et la solution. Les messages de luna suivent `LUNA_LANG`, et les codes restent les mêmes. Les messages ci-dessous sont en anglais.

## Commande ou option inconnue

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Cause : le nom de la commande n'est pas une commande de luna. Quand luna en trouve une proche, il la suggère.

Solution : lisez les commandes avec `luna --help`, et les options d'une commande avec `luna <command> --help`. Le code de sortie est `2`.

## Un script est introuvable

```text
luna: cannot open missing.lua: No such file or directory
```

Cause : le chemin est faux. Un chemin relatif part du dossier courant.

Solution : vérifiez le chemin, ou lancez la commande depuis le dossier qui contient le script.

## Un module est introuvable

```text
error[E0301]: module not found: helper
  --> main.lua:1
   |
 1 | local helper = require("helper")
   | ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: searched in:
    ./helper.lua
    ./lib/helper.lua
   = note: `luna --explain E0301`
```

Cause : `require("helper")` cherche `helper.lua` à côté du script d'entrée, puis dans son dossier `lib/`. Le message liste les endroits où il a cherché.

Solution : déplacez `helper.lua` à côté du script d'entrée, ou dans `lib/`. Ou changez le nom dans le `require`. Les modules de `@std` s'appellent `@std.<name>`, comme dans `require("@std.fs")`.

## Un champ vaut nil

```text
error[E0204]: attempt to call field 'raed' (a nil value)
  --> typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `luna --explain E0204`
   = help: found by the linter: L1002 undefined-field: Undefined field `raed`.
stack traceback:
	typo.lua:2: in main chunk
```

Cause : `fs.raed` n'est pas un champ du module. Le nom est mal écrit. Le linter a trouvé le champ et l'indique dans la ligne `help:`.

Solution : vérifiez l'orthographe dans la référence du module. Par exemple, `fs.read` lit un fichier. La ligne `help:` n'apparaît que lorsque luna peut lancer le linter. Il faut que `HOME` ou `LUNA_CACHE_DIR` soit défini, et `LUNA_LINT` ne doit pas valoir `off`.

## Une chaîne n'est pas fermée

```text
error[E0103]: unfinished string near '"unclosed'
  --> syntax.lua:1:7
   |
 1 | print("unclosed
   |       ^^^^^^^^^
   |
   = note: `luna --explain E0103`
   = help: found by the linter: L1000 parse-error: Missed symbol `"`.
```

Cause : la chaîne commence par `"` et aucun `"` ne la ferme sur cette ligne.

Solution : fermez la chaîne. Pour un texte qui s'étend sur plusieurs lignes, utilisez une chaîne longue, qui commence par `[[` et se termine par `]]`.

## Luna.toml est refusé

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Cause : un nom de paquet utilise des lettres minuscules, des chiffres, `_` et `-`, et il commence par une lettre. Le nom `Hello` ne respecte pas cette règle.

Solution : écrivez `name = "hello"`. Un projet sans table `[package]` échoue avec `Luna.toml: package: required table` et le code `E0603`. Chaque clé et ses valeurs autorisées figurent dans [Luna.toml](../reference/toml.md).

## Une cible est refusée

```text
error[E0403]: windows/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Cause : luna ne construit que des binaires Linux. Windows, macOS et WebAssembly sont prévus.

Solution : construisez pour l'une des cibles listées dans [Cibles et modes d'optimisation](../reference/targets.md).

## Un seul fichier de sortie pour plusieurs cibles

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Cause : `-o` nomme un seul fichier. Plusieurs cibles demandent un fichier chacune.

Solution : retirez `-o`, ou lancez `luna build` une fois pour chaque cible avec son propre `-o`.

## Pas d'endroit pour le cache

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Cause : `luna build` garde son cache dans un dossier. Il utilise `LUNA_CACHE_DIR`, puis `XDG_CACHE_HOME`, puis `HOME`. Aucune de ces variables n'est définie dans un environnement vide, comme `env -i`.

Solution : définissez `HOME`, ou définissez `LUNA_CACHE_DIR` sur un dossier où vous pouvez écrire. Voir [Variables d'environnement](../reference/environment.md).

## Aucun test trouvé

```text
no tests found
```

Cause : aucun fichier du dossier ne se nomme `test_*.lua` ou `*_test.lua`. Dans ce cas, luna se termine avec `0`, donc une vérification dans un script ne fait pas échouer le script.

Solution : nommez les fichiers de test `*_test.lua`, ou donnez un fichier directement à `luna test` : `luna test tests/greet_test.lua`.

## Un fichier de test n'existe pas

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Cause : le chemin donné à `luna test` n'existe pas.

Solution : vérifiez le chemin. Un chemin relatif part du dossier courant.

## Un test échoue

```text
sample_test.lua (0.10 s)
  ✗ adds
      sample_test.lua:2: expected 3, got 2
  ✓ works

failures:
  sample_test.lua › adds
      sample_test.lua:2: expected 3, got 2
  = note: `luna --explain E0801`

2 test(s) in 1 file(s): 1 passed, 1 failed (0.1 s)
```

Cause : une assertion n'était pas vraie, ou le test a levé une erreur. La ligne est celle de l'assertion. Le message indique la valeur attendue et la valeur obtenue.

Solution : corrigez le code, ou la valeur attendue si l'attente est fausse. Le code `E0801` est expliqué par `luna --explain E0801`.

## Le formateur modifierait un fichier

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Cause : `luna fmt --check` compare chaque fichier à son texte formaté. Il nomme les fichiers qui diffèrent et se termine avec `1`.

Solution : lancez `luna fmt` sans `--check`, qui écrit le texte formaté. Puis lancez de nouveau `luna fmt --check`.

## Erreur d'exécution avec une trace d'appels

Un script en échec affiche l'erreur avec son code, puis une trace d'appels. La trace liste les lignes en cours d'exécution, la dernière en premier. Voir [Codes d'erreur et de lint](../reference/codes.md) pour le code.

## Voir aussi

- [La commande luna](../reference/cli.md) : chaque commande et chaque option.
- [Codes d'erreur et de lint](../reference/codes.md) : le sens de chaque code.
