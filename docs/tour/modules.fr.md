---
title: Modules et require
order: 80
---

# Modules et require

À la fin de cette page, vous savez répartir un programme entre plusieurs fichiers, savoir où luna les cherche, et exécuter du code dans son propre environnement.

## Un module est un fichier qui renvoie une valeur

Un module est un fichier Lua qui renvoie une valeur, en général une table de fonctions. Les locales restent privées ; seule la table renvoyée est publique. Ne créez pas de globales dans un module.

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Enregistrez-le à côté de votre script et chargez-le avec `require("greet")`. Un point dans le nom désigne un dossier : `require("util.text")` charge `util/text.lua`.

## Où luna cherche

Dans `luna run`, luna cherche dans le dossier du script et dans son dossier `lib/`, et nulle part ailleurs sur le disque. La recherche part du script, et non de votre dossier de travail. Dans un projet créé par [`luna init`](../start/project.md), `src/main.lua` charge `src/greet.lua` de la même façon, et `luna test` ajoute le même dossier. [Projets et racines](../concepts/roots.md) donne les détails. Un module absent lève une erreur qui liste les emplacements essayés :

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Chargement unique

Le premier `require` exécute le fichier et range son résultat dans `package.loaded`. Les appels suivants renvoient la valeur rangée. `package.preload` contient des fonctions de chargement, exécutées avant toute recherche de fichier. Un module qui ne renvoie rien est rangé comme `true` :

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Deux modules qui se chargent mutuellement reçoivent une table inachevée : déplacez le code commun dans un troisième module.

## Modules standard

Les modules fournis avec luna sont `@std.<name>`, et `std.<name>` est un alias du même module. Dans un binaire compilé par `luna build`, ils sont inclus dans le binaire. Chaque module a sa page dans la [bibliothèque standard](../std/index.md) :

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Code issu de chaînes et d'environnements

`loadstring(text, name)` compile le texte et renvoie une fonction, ou `nil` et un message. `loadfile` fait de même pour un fichier, et `dofile` l'exécute aussi. En Lua 5.1, chaque fonction a un environnement, la table où vivent ses noms globaux (par défaut `_G`). `setfenv(f, env)` le modifie et `getfenv(f)` le lit : c'est ainsi qu'on exécute du code dans un sandbox :

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

Un environnement vide cache toutes les fonctions, même `print` : copiez-y les noms que vous autorisez. La fonction Lua 5.1 `module(name, ...)` crée des globales, et les versions ultérieures l'ont supprimée. Renvoyez plutôt une table.

Suite : [Métatables et objets](objects.md).
