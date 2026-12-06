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

Chaque module est suspendu au premier module qui l'a requis, dans l'ordre des `require`. `↑` marque un module déjà montré plus haut, `↺` un require qui ferme un cycle (les cycles sont listés avec leur chemin complet à la fin) et `◆` un module avec du code natif. Les modules d'une bibliothèque montrent le paquet entre crochets. Ajoutez `--std` pour déplier `@std` : ses modules, ses parties internes et ses cœurs natifs. `--depth 2` coupe l'arbre à deux niveaux.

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

Une image demande `-o fichier` ou un tube : `luna graph --format svg -o modules.svg`. Le SVG n'a pas de scripts, suit le thème clair et sombre, et chaque module est un groupe avec un titre qui montre son chemin et sa taille au survol.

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

`--sizes` ajoute deux colonnes : ce que chaque module ajoute à un binaire et ce que le retirer économiserait, en ne comptant que ce que rien d'autre ne requiert. Les modules Lua pèsent leur bytecode et les modules natifs de `@std` leur objet compilé pour la cible. Choisissez-les avec `-t` et `-O` comme dans `luna build`.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B
│   ├── util                                                                    220 B
│   └── @std.tablex                                                           27.5 KB
└── @std.int64 ◆                                                              41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Voir les paquets

`luna graph --deps` montre les paquets de `Luna.lock`, chacun avec sa version figée et les modules qu'il fournit, sous les paquets qui le requièrent.

## Dans le site de documentation

`luna doc` ajoute une page « Graphe des modules » au site d'un projet avec entrée : le SVG et l'arbre en texte, chaque nom lié à la page de son module.
