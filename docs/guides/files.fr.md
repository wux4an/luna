---
title: Lire, écrire et surveiller des fichiers
order: 120
---

# Lire, écrire et surveiller des fichiers

[`@std.fs`] lit et écrit des fichiers, liste des dossiers et surveille les changements. [`@std.path`] construit et découpe les chemins qu'il utilise. Chaque fonction qui peut échouer renvoie `nil`, un message et un code : vérifiez le résultat avant de l'utiliser.

## Lire un fichier

[`fs.read`] renvoie le fichier entier sous forme de chaîne. Vérifiez le premier résultat, qui vaut `nil` en cas d'échec :

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

Un fichier absent donne `nil`, un message et le code `not_found` :

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Écrire et ajouter

[`fs.write`] crée le fichier ou remplace son contenu. [`fs.append`] ajoute à la fin. Avec `parents = true`, `fs.write` crée les dossiers manquants au-dessus du fichier :

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

Avec `atomic = true`, `fs.write` écrit un fichier temporaire, puis le renomme sur la cible. Un lecteur voit alors l'ancien texte ou le nouveau, jamais un mélange des deux.

## Lire un fichier ligne par ligne

[`fs.lines`] renvoie un itérateur sur les lignes, sans leurs sauts de ligne. Une dernière ligne sans saut de ligne est incluse :

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## Lister un dossier

[`fs.list`] renvoie les noms d'un dossier, triés. [`fs.walk`] renvoie chaque entrée sous un dossier, en profondeur d'abord, et [`fs.glob`] renvoie les chemins qui correspondent à un motif :

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Vérifier un chemin

[`fs.exists`] indique si un chemin existe. [`fs.is_file`] et [`fs.is_dir`] indiquent ce qu'il est. [`fs.stat`] renvoie la taille en octets, la date de modification et le type d'un chemin :

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Construire des chemins

[`path.join`] assemble ses parties avec `/` et nettoie le résultat. [`path.basename`], [`path.dirname`] et [`path.ext`] découpent un chemin :

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Utiliser un dossier temporaire

[`fs.temp_dir`] crée un dossier que seul cet utilisateur peut lire. Supprimez-le avec [`fs.remove`] et `recursive = true` quand le travail se termine :

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Surveiller les changements

[`fs.watch`] signale les fichiers et dossiers qui changent. Son itérateur `events` attend le prochain lot de changements, donc la boucle ci-dessous tourne jusqu'à l'arrêt du programme :

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Chaque événement a un `kind` qui vaut `create`, `modify` ou `remove`, ainsi que le `path` qui a changé. Un enregistrement atomique est un `modify`.

## Ce qui peut mal tourner

- `not_found` : le chemin n'existe pas. Vérifiez le chemin avant de le lire.
- `permission` : le programme ne peut pas lire ou écrire ce chemin. Vérifiez les droits avec [`fs.stat`].
- `exists` : [`fs.mkdir`] a trouvé un chemin qui existe déjà. Utilisez `parents = true` pour ignorer les dossiers existants.

## Voir aussi

- [Lire les fichiers de configuration](settings.md) : les formats des fichiers de configuration.
- [Redémarrer à chaque enregistrement](watch.md) : comment `luna run --watch` utilise le même surveillant.
