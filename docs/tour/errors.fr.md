---
title: Erreurs
order: 50
---

# Erreurs

`error` arrête le programme avec une valeur. Le plus souvent, la valeur est un message. `pcall` exécute une fonction et attrape une erreur, si bien que le programme continue :

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

Le second argument de `error` indique où pointe le message. `0` n'ajoute aucune position, comme ci-dessus. `1`, la valeur par défaut, ajoute le fichier et la ligne où `error` a été appelé. `2` désigne l'appelant. La valeur peut être n'importe quelle valeur Lua, pas seulement une chaîne :

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` prend à la place un gestionnaire. Le gestionnaire s'exécute au moment de l'erreur, et son résultat devient la valeur de l'erreur. En Lua 5.1, `xpcall` ne passe aucun argument supplémentaire à la fonction, donc enveloppez l'appel dans une fonction :

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Vérifier une valeur avec assert

`assert(value, message)` renvoie `value` quand elle est vraie. Sinon, elle lève `message`. Utilisez-la quand un échec doit arrêter le programme :

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## Les échecs attendus renvoient un code

Les fonctions qui peuvent échouer pour une raison normale ne lèvent pas d'erreur. Elles renvoient `nil`, un message et un code stable. luna appelle cela la convention d'erreur, et chaque module [`@std`](../std/index.md) la suit. Le code indique à votre programme quoi faire, et le message s'adresse aux personnes :

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Si vous ne voulez pas gérer ce cas, `assert` transforme l'échec en erreur :

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un mauvais argument, comme un nombre à la place d'un chemin, est un bogue dans votre code. La fonction lève alors une erreur. [La bibliothèque standard](../concepts/std.md) explique la convention en détail.

Suite : [Modules et require](modules.md).
