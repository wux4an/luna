---
title: Lancer d'autres programmes
order: 190
---

# Lancer d'autres programmes

[`@std.process`] lance d'autres programmes et lit ce qu'ils affichent, ou les démarre et communique avec eux pendant qu'ils tournent. Donnez le programme et ses arguments sous forme de liste. Les exemples ci-dessous lancent `luna` lui-même, qui est toujours présent, afin de pouvoir s'exécuter dans les tests. Les autres programmes suivent le même modèle.

## Lancer un programme et lire sa sortie

[`process.run`] exécute un programme jusqu'à sa fin et renvoie le résultat. Le résultat contient le code de sortie dans `code`, la sortie dans `stdout` et `stderr`, et le drapeau `ok`, qui vaut `true` pour le code `0` :

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

Un programme qui se termine avec un autre code n'est pas une erreur pour [`process.run`]. Vérifiez `ok` ou `code` :

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] est la forme courte pour un programme qui doit réussir. Il renvoie la sortie, ou `nil` avec un message et un code quand le programme échoue.

## Régler le dossier et une limite de temps

Passez `cwd` pour lancer le programme dans un autre dossier. Passez `timeout` en secondes, et le programme est arrêté quand le temps est écoulé. Le résultat a alors `timed_out` à `true` :

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Communiquer avec un programme en cours

[`process.spawn`] démarre le programme et rend la main aussitôt. Avec `stdin = "pipe"` et `stdout = "pipe"`, l'entrée et la sortie du programme sont des tubes que le programme peut lire et écrire pendant qu'il tourne. Attendez le programme avec `child:wait` :

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## Ce qui peut mal tourner

- `not_found` : le programme n'est pas dans `PATH`. Donnez son chemin complet, ou vérifiez l'orthographe.
- `permission` : le fichier n'est pas exécutable. Vérifiez ses droits avec [`fs.stat`].
- Un programme qui attend une entrée ne se termine pas. Donnez une valeur à `stdin`, ou fermez-la, ou donnez un `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## Voir aussi

- [Exécuter des tâches en même temps](tasks.md) : attendre plusieurs programmes à la fois.
- [Lire, écrire et surveiller des fichiers](files.md) : les fichiers qu'un programme lit et écrit.
