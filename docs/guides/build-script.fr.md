---
title: Exécuter du code avant la compilation
order: 120
---

# Exécuter du code avant la compilation

Un projet peut avoir un `build.lua` à sa racine. `luna build` l'exécute avant de compiler le programme, comme Cargo exécute `build.rs`. Le script génère des modules et des fichiers Lua, compile du C avec le compilateur de luna, télécharge des sources, lance des outils et dit quoi lier. Ensuite la compilation continue avec ce que le script a produit.

Le script utilise [`@std.build`], qui n'existe que dans `build.lua`. Les exemples ci-dessous sont montrés tels qu'on les écrit dans ce fichier, donc leurs blocs ne s'exécutent pas dans les tests.

## Quand le script s'exécute

`luna build`, `luna run` et `luna test` exécutent d'abord `build.lua`, en mode projet. `luna run app.lua` et `luna build app.lua` ne l'exécutent jamais, et `luna lint`, `luna doc` et `luna lsp` lisent ce que la dernière exécution a généré.

`luna build` exécute le script une fois pour chaque cible. `luna run` et `luna test` l'exécutent pour cette machine, en mode `debug`.

Le script ne se réexécute que si quelque chose qu'il a lu a changé : un fichier lu, les fichiers qu'une source C inclut, une variable d'environnement, une permission accordée ou refusée, `build.lua` lui-même, luna, la cible, le mode, `SOURCE_DATE_EPOCH` ou `[build]`. Sinon, luna réutilise les résultats. Un fichier que seul un outil lit, comme un schéma, demande `build.input("schema.sql")`.

Pour utiliser un autre fichier, ou aucun, définis `script` dans `Luna.toml` :

```toml
[build]
script = "tools/build.lua"
```

`script = false` n'exécute aucun script.

## Génère un module et un fichier

`build.module` ajoute un module Lua au programme. `build.file` ajoute un fichier que [`embed.file`] lit comme `@build/<chemin>` :

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

Le programme appelle `require("version")` et `embed.file("@build/banner.txt")`. Ils fonctionnent pareil dans `luna run`, `luna test` et un binaire compilé. Le module ne peut pas avoir le nom d'un module de tes sources : c'est l'erreur `E1104`.

`build.target` est ce pour quoi le programme est fait, et `build.host` est la machine qui exécute la compilation. Pour façonner le programme, utilise `build.target`.

## Compile du C dans un module natif

`build.cc` compile du C et du C++ avec le compilateur de luna, pour la cible ou, avec `host = true`, pour cette machine. `build.native` lie les objets au programme comme un module :

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

Le fichier C exporte `luaopen_fast`, et le programme appelle `require("fast")`. Un programme qui ne requiert pas le module ne le contient pas. Les objets sont mis en cache selon ce que lit le compilateur, donc une deuxième exécution ne compile rien.

Le compilateur suit les règles du script. Il écrit seulement dans le cache de luna, et un fichier qu'il lit (un header, un fichier d'`#embed`, une source) hors du projet demande `read:<chemin>` (`E1102`). `flags` n'accepte que des flags qui ne peuvent pas nommer un fichier : avertissements (`-W<nom>`), optimisation (`-O`), options de génération de code de `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` et `-std`. Tout autre flag (`-o`, `-MF`, `-include`, `-I`, `@fichier`, `-fproc-stat-report=…`) est refusé (`E1103`) : utilise `includes`, `defines` et `std`. Une source peut demander avec `__has_include` si un fichier hors du projet existe ; elle n'apprend rien de plus. Une source est du C ou du C++ (`.c`, `.cc`, `.cpp`, `.cxx`) : les fichiers d'assembleur, et l'assembleur en ligne avec `.incbin`, `.include`, `.macro` ou `.rept` (l'assembleur lit des fichiers que la liste des dépendances ne montre pas), sont refusés (`E1103`).

luna est un binaire statique et ne charge aucun objet partagé, donc un module natif est lié dans un programme. `luna build` le lie. `luna run` compile le projet pour cette machine en mode `debug` et exécute ce programme. `luna test` fait de même pour chaque fichier de test qui requiert un module natif (directement ou par un module de `src/`) : il compile ce fichier en un programme pour cette machine en mode `debug` et l'exécute avec le même rapport, filtre, délai et snapshots. Les fichiers qui n'en requièrent aucun s'exécutent dans luna comme toujours. Seuls les benchmarks (`--bench`) et les doctests ne peuvent pas charger un module natif (`E1108`). Les `require` d'un fichier de test sont cherchés quand le programme est compilé, comme `luna build` les cherche : un nom écrit comme chaîne. Un `package.path` que le fichier change, ou un nom qu'il calcule, n'est pas suivi. Ces programmes sont liés un par un, même avec `-j`.

## Lance des outils et télécharge des sources

`build.run` exécute luna lui-même, un programme que le script a compilé, ou un programme de l'hôte. Chacun demande la permission `run`, plus bas. Il n'utilise pas de shell. `build.executable` lie un outil, et `inputs` nomme les fichiers que seul l'outil lit :

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` télécharge un fichier une fois. Tu donnes le SHA-256 du fichier, et luna le vérifie avant que quoi que ce soit n'utilise les octets. Un fichier avec un autre hash arrête la compilation (`E1109`). Le fichier est gardé par son hash, donc une deuxième compilation ne le télécharge plus. Un script ne lit que ce qu'il a téléchargé, pas ce que d'autres projets ont téléchargé :

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Donne des permissions

Le script s'exécute dans un sandbox. Son propre code lit les fichiers du projet et ceux de l'installation de luna qu'un compilateur lit (ses headers et ceux du runtime), et écrit seulement dans `build.out` ; luna écrit ce que le script demande (`build.module`, `build.file`, `build.install`) et la copie de l'éditeur, jamais à travers un lien. Tout le reste est une permission, comme dans Deno :

| Permission | Autorise | Option |
|---|---|---|
| `net` | `build.fetch` d'une URL `http` ou `https` | `--allow-net` |
| `run:<nom>` | `build.run` de luna (`run:luna`), d'un programme que le script a compilé (`run:<son nom>`) ou d'un programme de l'hôte | `--allow-run=<nom>` |
| `env:<NOM>` | `build.env("NOM")` | `--allow-env=<NOM>` |
| `read:<chemin>` | lire sous ce dossier | `--allow-read=<chemin>` |

Les options `--allow-run`, `--allow-env` et `--allow-read` prennent une liste séparée par des virgules, et autorisent tout leur genre quand elles n'ont pas de valeur. `-A` autorise tout. Mets dans `Luna.toml` les permissions dont un projet a toujours besoin :

```toml
[build]
allow = ["net", "run:docker"]
```

Quand le script a besoin d'une permission que tu n'as pas donnée et que luna tourne dans un terminal, luna demande. `y` autorise cet accès pour cette commande, `n` le refuse, et `A` autorise tous les accès de ce genre pour cette commande. Rien n'est retenu. Sans terminal, ou avec `--no-prompt`, l'accès est refusé, et le message nomme l'option et l'entrée de `allow` qui l'accordent (`E1102`).

Le sandbox confine le script Lua lui-même : il lit les fichiers du projet et ceux de l'installation de luna qu'un compilateur lit (ses headers et ceux du runtime), et écrire hors de `build.out` est refusé (`E1103`). Un programme que tu autorises à tourner, luna et les programmes que le script a compilés compris, tourne avec tes droits, hors du sandbox : avec `run:luna` le script peut lancer n'importe quelle commande de luna, comme `luna cc -o /n/importe/où`. Compiler avec `build.cc` ne demande pas de permission, et le compilateur suit les règles du script.

`allow` dans le `Luna.toml` d'un projet que tu clones donne ces permissions sans demander. Lis `[build]` et `build.lua` avant d'exécuter un projet qui n'est pas le tien.

## Compile sans programme Lua

Un projet peut n'être que son script de compilation. Définis `entry = false`, et `luna build` exécute le script et installe ce qu'il a produit dans `dist/`, ou dans le dossier de `-o` :

```toml
[build]
entry = false
```

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/tool.c" } })
local tool = build.executable({ name = "tool", objects = objects })
build.install(tool, "bin/tool")
```

`luna run` n'a aucun programme à exécuter dans un tel projet (`E1110`). `build.install` et le binaire lui-même n'écrivent pas à travers un lien : un `dist` qui est un lien, ou un dossier de la destination qui en est un, est refusé (`E1112`).

## Dis ce que tu as fait

`build.summary` dit à luna ce que le script a fait. luna l'écrit comme dernière ligne de la compilation, dans son style et sa langue :

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` est obligatoire. `count` (un nombre entier), `unit`, `into` et `link` sont du texte facultatif. `message` remplace la phrase de luna, et les champs remplissent ses `{accolades}` :

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

Les couleurs arrivent à un terminal et sont retirées dans un tube ou avec `NO_COLOR`. Le script ne peut pas demander au terminal sa profondeur : donne-en une à `color.paint`. Tout autre caractère de contrôle est retiré. `build.summary` est une donnée et n'a pas besoin de permission. Appelle-le une fois : un deuxième appel, un champ qui n'existe pas ou un mauvais type est une erreur. Sans lui, une compilation sans programme Lua dit combien de fichiers elle a installés.

## Utilise les modules générés dans l'éditeur

La dernière exécution copie aussi les modules et les fichiers dans `.luna/build/` du projet. `luna lint`, `luna doc` et `luna lsp` les lisent là, donc `require("version")` a ses types sans exécuter le script. `luna init` ajoute `.luna/` à `.gitignore`. L'éditeur ne propose `@std.build` que dans le script de compilation. Avec plusieurs cibles, elle garde les modules de la dernière. Elle n'est pas écrite à travers un lien : si `.luna` est un lien, luna le signale (`W1102`) et n'y touche pas.

## Garde la compilation reproductible

Les mêmes sources donnent le même binaire, depuis n'importe quel dossier. Les modules générés se nomment `@build/<nom>.lua`, et les objets sont compilés avec les prefix maps de luna. Le script ne peut lire ni l'horloge ni les nombres aléatoires : `os.time()` vaut `SOURCE_DATE_EPOCH`, ou 0, et les nombres aléatoires sont fixes. Les sources C voient la même chose : `__DATE__`, `__TIME__` et `__TIMESTAMP__` sont cette date. `tostring` d'une table ou d'une fonction montre un numéro, pas une adresse ; l'ordre de `pairs` sur des clés qui ne sont pas des chaînes n'est pas fixe, donc ne le laisse pas décider de ce que le script génère. `SOURCE_DATE_EPOCH` est un nombre entier de secondes en chiffres ; toute autre chose est `E1113`.

## Ce qui peut mal tourner

- Le script s'est arrêté sur une erreur : le message donne la ligne de `build.lua` (`E1101`).
- Une étape C a échoué : les messages du compilateur viennent d'abord (`E1106`).
- `@std.build` a été requis hors du script de compilation (`E1111`).

## Voir aussi

- [Compiler du C avec luna cc](native.md) : utilise le compilateur à la main.
- [Intégrer des fichiers dans le binaire](embed.md) : lis les fichiers que le script génère.
- [Configurer un projet](config.md) : la table `[build]`.
