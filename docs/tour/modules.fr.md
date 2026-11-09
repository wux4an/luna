---
title: Modules et require
order: 60
---

# Modules et require

Un module est un fichier Lua qui renvoie une valeur, en général une table de fonctions. `require` charge un module par son nom, l'exécute une seule fois et garde le résultat. Ce fichier est un module :

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Enregistrez-le à côté de votre script. Le script le charge avec `require("greet")`, ce qui désigne le fichier `greet.lua`. Un point dans le nom désigne un dossier : `require("util.text")` charge `util/text.lua`. Luna cherche dans le dossier du script et dans son dossier `lib/`.

Dans un projet créé par [`luna init`](../start/project.md), `src/main.lua` charge `src/greet.lua` de la même façon, car les deux fichiers sont dans `src/`.

## Chargement unique

Le second `require` d'un nom n'exécute pas le fichier à nouveau. Il renvoie la table du premier appel :

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Modules standard

Les modules fournis avec luna se nomment `@std.<name>`. Le nom `std.<name>` est un alias du même module, si bien que les deux formes renvoient une seule table :

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

Ces pages écrivent les modules standard sous la forme [`@std.json`] ou [`@std.fs`]. Chaque module a sa propre page dans la [bibliothèque standard](../std/index.md).

Suite : [Métatables et objets](objects.md).
