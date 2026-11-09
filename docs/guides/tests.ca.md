---
title: Organitza i filtra les proves
order: 20
---

# Organitza i filtra les proves

`luna test` troba els fitxers de prova d'un projecte, executa cadascun en el seu propi procés i imprimeix els resultats. Aquesta guia mostra com posar nom als fitxers, agrupar les proves, executar-ne algunes i fixar els límits.

## Posa nom als fitxers de prova

Posa a un fitxer de prova el nom `test_*.lua` o `*_test.lua`. En un directori, `luna test` troba aquests fitxers a qualsevol profunditat, excepte en directoris ocults. En un projecte, mira a `tests` i `src` per defecte. La clau `[test] paths` de `Luna.toml` canvia aquesta llista.

Un fitxer que dones a la línia d'ordres s'executa, sigui quin sigui el seu nom:

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Escriu una prova

Un fitxer de prova requereix [`@std.test`] i crida `test` amb un nom i una funció. Dins de la funció, `test.eq` compara dos valors, en profunditat. Falla quan són diferents:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Executar el fitxer imprimeix una línia per a cada prova:

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Agrupa proves amb describe

[`test.describe`] agrupa proves sota un nom. El nom de cada prova esdevé `grup > prova`, i el filtre fa servir aquest nom complet. Un grup pot contenir grups. [`test.before_each`] executa la seva funció abans de cada prova del grup, i [`test.after_each`] n'executa una després de cada una.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
  local name
  test.before_each(function() name = "Luna" end)

  test("says hello", function()
    test.eq(greet.hello(name), "Hello, Luna!")
  end)
end)
```

## Executa una prova per a cada cas

[`test.each`] fa una prova per a cada cas d'una llista. Un cas és una taula. El seu camp `name` dona nom a la prova. Sense nom, la prova es diu `case 1`, `case 2` i així successivament:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.each({
  { name = "Ada", want = "Hello, Ada!" },
  { name = "Bo", want = "Hello, Bo!" },
}, function(case)
  test.eq(greet.hello(case.name), case.want)
end)
```

## Salta una prova o marca-la com a pendent

[`test.skip`] manté una prova al fitxer sense executar-la. [`test.todo`] nomena una prova que encara has d'escriure. Totes dues s'informen, i cap no fa fallar l'execució. [`test.only`] executa només les proves marcades amb ell, i salta les altres del fitxer. Elimina `only` abans de fer commit.

```text
tests/features_test.lua (0.08 s)
  ✓ greet > says hello
  ✓ greet > Ada
  ✓ greet > Bo
  - greet > needs a terminal (skipped)
  - greet > greets in Spanish (todo)
  ✗ errors > raises on a number
      tests/features_test.lua:21: expected an error

failures:
  tests/features_test.lua › errors > raises on a number
      tests/features_test.lua:21: expected an error
      = help: found by the linter: L1003 param-type-mismatch: Cannot assign `integer` to parameter `string`.
  = note: `luna --explain E0801`

4 test(s) in 1 file(s): 3 passed, 1 failed, 1 skipped, 1 todo (5.3 s)
```

La prova que falla en aquesta sortida és `errors > raises on a number`. La seva funció no genera un error, així que [`test.raises`] falla. El linter afegeix la seva línia `help:` perquè la crida passa un número on la funció espera una cadena. El codi de sortida de l'execució és `1`.

## Executa les proves que coincideixen amb un nom

`--filter` accepta un patró de Lua. luna executa només les proves el nom complet de les quals coincideix amb ell. En un patró, escapa els caràcters `-`, `.` i `(` amb `%`:

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Executa fitxers en paral·lel i fixa un temps límit

`-j` fixa quants fitxers s'executen alhora. `--timeout` fixa el nombre de segons que pot durar un fitxer. Un fitxer que dura més s'atura, i falla:

```sh
luna test -j 4 --timeout 10
```

Sense aquests paràmetres, luna fa servir la configuració `[test]` de `Luna.toml`. Els valors per defecte són un fitxer per nucli i 60 segons. Vegeu [Luna.toml](../reference/toml.md).

## Compara un valor amb una instantània

[`test.snapshot`] compara un valor amb el text que va guardar una execució anterior. La primera execució escriu la instantània al costat del fitxer de prova, a `__snapshots__`. Quan la sortida canvia a propòsit, executa `luna test --update-snapshots` per escriure el text canviat.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Comprova els exemples de la documentació

Els exemples dels comentaris de documentació i de les guies també s'executen com a proves. A la sortida de dalt, `src/greet.lua` executa `doc: greet.hello (block 1)`. Vegeu [Documenta el teu codi](document.md).

## Què pot sortir malament

Cada problema té un codi. Executa `luna --explain` amb el codi per veure el text complet.

| Codi | Significat | Què fer |
|---|---|---|
| `E0801` | Una prova ha fallat: una afirmació no s'ha complert, o la prova ha generat un error. | Llegeix el valor esperat i l'actual al missatge. |
| `E0802` | El procés d'un fitxer ha acabat amb un error o un senyal. | Executa el fitxer sol amb `luna test <file>` i llegeix l'error. |
| `E0803` | Un fitxer ha superat el seu temps límit. | Augmenta `--timeout`, o fes més ràpida la prova lenta. |
| `E0804` | Un fitxer ha acabat abans d'informar dels seus resultats, per exemple després de `os.exit`. | Elimina la crida a `os.exit` de la prova. |

Sense cap fitxer que coincideixi amb el patró, `luna test` imprimeix `cap prova` i surt amb `0`. Vegeu [Resolució de problemes](../help/troubleshooting.md).

## Vegeu també

- [Mesura el codi](bench.md): les proves de rendiment dels fitxers `*_bench.lua`.
- [`@std.test`]: cada funció del mòdul de proves.
