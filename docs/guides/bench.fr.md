---
title: Mesurer le code
order: 30
---

# Mesurer le code

`luna test --bench` lance les benchmarks d'un projet. Il lance les fichiers nommés `*_bench.lua` ou `bench_*.lua`, un fichier à la fois. Chaque benchmark indique combien de temps dure un appel, et combien d'appels tournent par seconde.

## Écrire un benchmark

Un fichier de benchmark demande [`@std.bench`] et appelle [`bench.add`] avec un nom et une fonction. Luna appelle la fonction de nombreuses fois, et affiche une ligne pour chaque benchmark :

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Lancez les benchmarks du projet avec `luna test --bench` :

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

Les nombres dépendent de la machine et des autres programmes qu'elle exécute. Lancez le benchmark deux fois pour voir leur variation. La valeur `±` est l'écart type relatif des mesures.

## Comparer plusieurs fonctions

[`bench.group`] lance ses benchmarks l'un après l'autre, et les affiche ensemble à la fin du groupe. Le plus rapide est marqué. Les autres indiquent à quel point ils sont plus lents.

```lua no-run
local bench = require("@std.bench")

bench.group("repeat", function()
  bench.add("with string.rep", function()
    local _ = string.rep("x", 10)
  end)
  bench.add("with table.concat", function()
    local parts = {}
    for i = 1, 10 do parts[i] = "x" end
    local _ = table.concat(parts)
  end)
end)
```

## Lire les nombres dans le code

[`bench.run`] mesure une fonction et renvoie les statistiques. Il n'affiche rien. Le résultat contient les champs `mean` (secondes par appel), `ops` (appels par seconde), `rsd` (l'écart type relatif, en pourcentage), `samples` et `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Mesurer une boucle

Avec `loop = true`, luna appelle la fonction une fois par échantillon, avec un compteur `n`. La fonction exécute elle-même les `n` itérations. Utilisez cette forme quand le code de préparation doit rester hors de la boucle mesurée.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## Ce qui peut mal tourner

- `luna test --bench` affiche `no benchmarks found` quand aucun fichier ne correspond à `*_bench.lua` ou `bench_*.lua`. Un fichier de test n'est pas lancé comme benchmark.
- Les benchmarks tournent un fichier à la fois. Chaque fichier n'a pas de limite de temps, sauf si vous passez `--timeout`.
- Un benchmark trop court donne des nombres avec une grande valeur `±`. Donnez à la fonction plus de travail par appel, ou utilisez `loop = true`.

## Voir aussi

- [Organiser et filtrer les tests](tests.md) : les fichiers de test que `luna test` lance par défaut.
- [`@std.bench`] : les options de chaque fonction et les champs d'un résultat.
