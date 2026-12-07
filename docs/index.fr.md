---
title: luna
order: 0
---

# luna

Luna est un runtime et des outils Lua 5.1 dans un seul exécutable statique. `luna run` lance un script Lua. `luna build` transforme ce même script en binaire autonome, sans runtime ni bibliothèque partagée à installer.

```lua no-run
local server = require("@std.http.server")

local app = server.app()
app:get("/", function(c) return c:text("Hello from one file") end)
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
assert(app:listen(":8080"))
```

Compilez le script en un seul fichier, puis lancez ce fichier sur n'importe quelle machine x86_64 Linux :

```sh
luna build hello.lua -o hello
./hello
```

Demandez une salutation au serveur depuis un autre terminal :

```sh
curl localhost:8080/hello/Ada
```

```text
{"hello":"Ada"}
```

Le binaire contient la machine virtuelle Lua et seulement les modules standard qu'utilise le programme. L'exécutable `luna` contient aussi un compilateur C et C++, donc `luna cc` et `luna c++` compilent ces programmes également.

## Quatre points d'entrée

- **Vous découvrez Lua ?** Lisez [Commencer ici](start/index.md), puis [Un tour de Lua](tour/index.md).
- **Vous connaissez Lua ?** Lisez [Concepts](concepts/index.md), puis [Construire un vrai programme](projects/index.md).
- **Vous avez besoin d'une réponse maintenant ?** Consultez les [guides pratiques](guides/index.md), le [livre de recettes](cookbook/index.md) ou la [bibliothèque standard](std/index.md).
- **Vous évaluez luna ?** Lisez [luna et les autres outils](help/compare.md). Il indique quand luna n'est pas le bon choix.

## Statut

Luna est en pré-alpha. Les fonctions marquées comme faites fonctionnent et ont des tests, mais attendez-vous à des changements incompatibles. La première version publiée est Alba (0.1.0) : [téléchargez-la ou compilez luna à partir des sources](start/install.md).

Luna fonctionne sur x86_64 Linux. Il compile des programmes pour `linux/amd64`, `linux/arm64` et `linux/rv64`. Il compile aussi pour Windows (`windows/amd64`) et macOS (`macos/arm64`, `macos/amd64`), avec moins de modules `@std` pour l'instant (voir [Cibles](reference/targets.md)). WebAssembly est prévu.

## Pour les agents d'IA

[`llms.txt`](llms.txt) liste chaque page de ce site en Markdown. [`llms-full.txt`](llms-full.txt) contient toute la référence de l'API dans un seul fichier.
