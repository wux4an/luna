---
title: La bibliothèque standard
order: 40
---

# La bibliothèque standard

`@std` est la bibliothèque standard de luna. Elle contient des modules pour les fichiers, les processus, le texte et les formats de données, le temps, le réseau, HTTP, les bases de données, la concurrence, la cryptographie et les programmes en ligne de commande. Vous chargez un module avec `require("@std.json")`. L'alias `std.json` charge la même table, donc les deux noms fonctionnent.

Trois décisions façonnent la bibliothèque, et le reste de cette page les explique.

## Une seule convention d'erreur

Une fonction qui peut échouer pour une raison normale renvoie trois valeurs : `nil`, un message pour les personnes, et un code pour les programmes. Le code est une courte chaîne qui ne change jamais de sens. Votre programme se branche sur le code, et il vous affiche le message, à vous ou à la personne qui lance le programme :

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

Les codes renvoyés par les modules viennent d'une seule liste. Les plus courants sont les suivants :

| Code | Signification |
|---|---|
| `not_found` | Un fichier, un dossier, un programme ou un processus n'existe pas. |
| `exists` | Ce que vous avez demandé de créer existe déjà. |
| `permission` | Le système n'autorise pas l'opération. |
| `invalid` | L'entrée est mal formée, par exemple un texte JSON ou une date. |
| `timeout` | Une limite de temps a été atteinte. |
| `limit` | L'entrée ou la sortie a dépassé une limite que la fonction impose. |
| `closed` | L'entrée s'est terminée avant que la fonction ait ce dont elle avait besoin. |
| `io` | Toute autre erreur venant du système. |

Un mauvais argument est un bogue de votre programme, et non une situation à gérer. Une fonction qui reçoit un mauvais argument, comme un nombre là où un chemin est attendu, lève une erreur à l'appel. L'erreur nomme la ligne de l'appelant.

Les itérateurs suivent la même règle. Un itérateur qui ne peut pas renvoyer `nil` sans terminer sa boucle transmet l'erreur comme un élément. Chaque module indique comment ses itérateurs signalent les erreurs.

## Chaque module documente ses fonctions avec des exemples

Chaque fonction de `@std` a une entrée de référence avec un exemple, et chaque exemple s'exécute comme un test. Les tests vérifient la documentation autant que le code : quand un exemple cesse d'être vrai, son test échoue. Lisez une entrée dans le terminal avec `luna doc @std.json.decode`.

## Seulement ce que vous utilisez dans un binaire

Un binaire contient les modules standard que son programme requiert, et aucun autre. Luna les liste dans son rapport de construction, comme le montre [Une commande todo](../projects/todo.md). Un module entraîne avec lui les modules dont il dépend, donc le rapport peut lister davantage que ce que le programme nomme.

Certains modules sont mixtes : une API Lua par-dessus un noyau natif écrit en C. Vous ne voyez que l'API Lua. Le noyau C est lié quand un module en a besoin, et il est compilé pour chaque cible.

## Pourquoi une seule convention

Chaque module échoue de la même façon, donc vous apprenez la convention une seule fois. L'alternative serait que chaque module invente ses propres erreurs, avec des exceptions à certains endroits et `nil` à d'autres. Vous devriez alors lire le source de chaque module pour savoir ce qui peut arriver. Avec une seule convention, `assert` transforme n'importe quel échec en erreur quand vous ne voulez pas le gérer, comme le montre [Les erreurs](../tour/errors.md).

Voir aussi : [Codes d'erreur](errors.md) pour les codes que luna affiche, et la [bibliothèque standard](../std/index.md) pour chaque module.
