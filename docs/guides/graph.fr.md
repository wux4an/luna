---
title: Voir comment les modules s'assemblent
order: 25
---

# Voir comment les modules s'assemblent

`luna graph` montre comment un programme est fait de modules : quel module dépend duquel, ce qui vient de `@std` et de vos bibliothèques, où sont les cycles et ce que chaque pièce ajoute à un binaire. Il lit les mêmes `require` littéraux que `luna build` trouve dans le bytecode, donc il n'exécute jamais votre programme.

## Lire l'arbre

Sans argument, `luna graph` dessine l'entrée du projet et ce qu'elle requiert. Un fichier convient aussi : `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Chaque module est suspendu au premier module qui l'a requis, dans l'ordre des `require`. `↑` marque un module déjà montré plus haut, `↺` un require qui ferme un cycle (les cycles sont listés avec leur chemin complet à la fin) et `◆` un module avec du code natif. Les modules d'une bibliothèque montrent le paquet entre crochets. Ajoutez `--std` pour déplier `@std` : ses modules, ses parties internes et ses cœurs natifs. `--depth 2` garde ce qui est à deux `require` au plus de l'entrée, comptés par le chemin le plus court (ce que l'entrée requiert elle-même reste toujours à 1) ; un module qui a perdu ce qu'il requiert finit par `…`. Les marques atténuées disent `généré` pour un module que `build.lua` a fait et `non récupéré` pour une dépendance dont les fichiers ne sont pas sur le disque. L'arbre tient dans la largeur du terminal : un nom long est coupé avec `…` et une chaîne profonde replie son indentation en `…(+N)`.

## Choisir un format

`--format` choisit comment le graphe est écrit :

| Format | Ce que vous obtenez |
|---|---|
| `tree` | l'arbre ci-dessus, par défaut |
| `grouped` | les modules du projet, puis les paquets et `@std` en blocs, avec qui les utilise |
| `dot` | DOT de Graphviz, pour d'autres outils |
| `json` | le même graphe avec `version`, `nodes`, `edges` (avec la ligne de chaque `require`) et `cycles`, pour les programmes et les agents |
| `svg` | une image que luna dessine, avec `--layout down\|right\|radial` et `--style box\|dot` |
| `treemap` | un SVG dont les rectangles sont ce que chaque module ajoute à un binaire |

Une image demande `-o fichier` ou un tube : `luna graph --format svg -o modules.svg`. Le SVG n'a pas de scripts, suit le thème clair et sombre, et chaque module est un groupe avec un titre qui montre son nom, son paquet et son chemin au survol et, avec `--sizes`, sa taille et ce que le retirer économiserait.

## Trouver qui utilise un module

`--focus` garde ce dont un module dépend et ce qui l'utilise :

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## Voir ce que pèse chaque module

`--sizes` ajoute deux colonnes : ce que chaque module ajoute à un binaire et ce que le retirer économiserait, en ne comptant que ce que rien d'autre ne requiert. Les modules Lua pèsent leur bytecode et les modules natifs de `@std` leur objet compilé pour la cible. Choisissez-les avec `-t` et `-O` comme dans `luna build` ; ils n'ont de sens qu'avec `--sizes` (ou `--format treemap`) et sans lui ce sont une erreur d'usage.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B       471 B
│   ├── util                                                                    220 B       220 B
│   └── @std.tablex                                                           27.5 KB     27.5 KB
└── @std.int64 ◆                                                              41.3 KB     41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Voir les paquets

`luna graph --deps` montre les paquets de `Luna.lock`, chacun avec sa version figée et les modules qu'il fournit, sous les paquets qui le requièrent. Un paquet déjà montré est marqué `↑`, un qui revient à un paquet plus haut `↺` et un que le lock n'a pas `(absent de Luna.lock)`. Un projet qui déclare `[dependencies]` mais n'a pas de `Luna.lock` reçoit une erreur qui renvoie à `luna tidy`.

## Ce qu'il faut savoir

- `luna graph` ne récupère jamais rien. Il lit `Luna.lock` et ce que contient `.luna/deps` : une dépendance dont les fichiers n'y sont pas est un nœud marqué `non récupéré` (`luna tidy` les récupère). Il n'écrit rien dans `.luna/` ; seul le `build.lua` du projet s'exécute, comme dans `luna build`.
- Chaque `require` littéral est une arête, y compris celui d'une fonction : un `require` paresseux (qui évite un cycle au chargement, comme celui entre `@std.tty` et `@std.color`) apparaît donc comme un cycle.
- Un module introuvable, ou un fichier qui ne compile pas, arrête le graphe avec l'erreur que donnerait `luna build`.
- `-o` n'écrase jamais un module du programme.

## Dans le site de documentation

`luna doc` ajoute une page « Graphe des modules » au site d'un projet avec entrée : le SVG et l'arbre en texte, chaque nom lié à la page de son module.
