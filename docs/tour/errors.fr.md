---
title: Erreurs
order: 70
---

# Erreurs

À la fin de cette page, vous savez lever et attraper des erreurs, leur attacher des données, et suivre la convention de luna pour les échecs prévus. Une erreur est un appel à `error`, et `pcall` joue le rôle de `try`.

## Lever et attraper

`error(value)` déroule la pile. La valeur peut être n'importe quelle valeur Lua. `pcall(f, ...)` renvoie `true` et les résultats de `f`, ou `false` et la valeur de l'erreur. Une erreur que personne n'attrape arrête le script : luna affiche le message et une trace d'appels (traceback), puis quitte avec un code de sortie non nul.

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## Où pointe le message

Pour une chaîne, `error` ajoute la position d'un emplacement de la pile d'appels, choisi par le second argument. Le niveau `1` (par défaut) est la ligne qui a appelé `error`. Le niveau `2` est la ligne qui a appelé votre fonction, ce qui convient aux vérifications d'arguments. Le niveau `0` n'ajoute rien :

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Assert

`assert(value, message)` renvoie tous ses arguments quand `value` est vrai. Sinon, il lève `message`, ou `"assertion failed!"` :

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Gestionnaires et relance

`xpcall(f, handler)` appelle `handler` à l'endroit de l'erreur, avant que la pile ne se déroule. Passez `debug.traceback` pour obtenir la pile. En Lua 5.1, `xpcall` ne transmet aucun argument à `f`, donc enveloppez l'appel. Pour ne traiter une erreur que dans certains cas, attrapez-la et relancez-la avec le niveau `0` :

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## Les échecs prévus renvoient un code

Une fonction qui échoue pour une raison normale, comme un fichier absent, ne lève pas d'erreur. Elle renvoie `nil`, un message et un code stable. luna appelle cela la convention d'erreur, et chaque module de [`@std`](../std/index.md) la suit. Le code est destiné à votre programme, et le message aux personnes :

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Pour arrêter le programme en cas d'échec, enveloppez l'appel dans `assert` ; il prend le message comme second argument :

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un mauvais argument, comme un nombre à la place d'un chemin, est un bogue dans votre code : la fonction lève donc une erreur. [La bibliothèque standard](../concepts/std.md) explique la convention en détail.

Suite : [Modules et require](modules.md).
