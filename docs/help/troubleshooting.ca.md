---
title: Resolució de problemes
order: 20
---

# Resolució de problemes

Cada secció comença amb el text que imprimeix luna, copiat d'una execució real. Després dona la causa i la solució. Els missatges de luna segueixen `LUNA_LANG`, i els codis es mantenen igual. Els missatges de sota són en anglès.

## Ordre o opció desconeguda

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Causa: el nom de l'ordre no és una que luna tingui. Quan luna troba un nom semblant, el suggereix.

Solució: llegeix les ordres amb `luna --help`, i les opcions d'una ordre amb `luna <command> --help`. El codi de sortida és `2`.

## No es troba un script

```text
luna: cannot open missing.lua: No such file or directory
```

Causa: el camí és incorrecte. Un camí relatiu comença al directori actual.

Solució: revisa el camí, o executa l'ordre des del directori que conté l'script.

## No es troba un mòdul

```text
error[E0301]: module not found: helper
  --> main.lua:1
   |
 1 | local helper = require("helper")
   | ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: searched in:
    ./helper.lua
    ./lib/helper.lua
   = note: `luna --explain E0301`
```

Causa: `require("helper")` busca `helper.lua` al costat de l'script d'entrada, i després al seu directori `lib/`. El missatge llista els llocs on ha buscat.

Solució: mou `helper.lua` al costat de l'script d'entrada, o a `lib/`. O canvia el nom al `require`. Els mòduls de `@std` es diuen `@std.<name>`, com a `require("@std.fs")`.

## Un camp és nil

```text
error[E0204]: attempt to call field 'raed' (a nil value)
  --> typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `luna --explain E0204`
   = help: found by the linter: L1002 undefined-field: Undefined field `raed`.
stack traceback:
	typo.lua:2: in main chunk
```

Causa: `fs.raed` no és un camp del mòdul. El nom està mal escrit. El linter ha trobat el camp i ho diu a la línia `help:`.

Solució: comprova l'ortografia amb la referència del mòdul. Per exemple, `fs.read` llegeix un fitxer. La línia `help:` només apareix quan luna pot executar el linter. Necessita que `HOME` o `LUNA_CACHE_DIR` estiguin definits, i que `LUNA_LINT` no sigui `off`.

## Una cadena no està tancada

```text
error[E0103]: unfinished string near '"unclosed'
  --> syntax.lua:1:7
   |
 1 | print("unclosed
   |       ^^^^^^^^^
   |
   = note: `luna --explain E0103`
   = help: found by the linter: L1000 parse-error: Missed symbol `"`.
```

Causa: la cadena comença amb `"` i cap `"` no la tanca en aquella línia.

Solució: tanca la cadena. Per a un text que ocupa diverses línies, usa una cadena llarga, que comença amb `[[` i acaba amb `]]`.

## Luna.toml es rebutja

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Causa: un nom de paquet usa lletres minúscules, dígits, `_` i `-`, i comença amb una lletra. El nom `Hello` incompleix la regla.

Solució: escriu `name = "hello"`. Un projecte sense una taula `[package]` falla amb `Luna.toml: package: required table` i el codi `E0603`. Cada clau i els seus valors permesos són a [Luna.toml](../reference/toml.md).

## Un objectiu es rebutja

```text
error[E0403]: freebsd/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Causa: luna només compila binaris de Linux. Windows, macOS i WebAssembly estan previstos.

Solució: compila per a un dels objectius de [Objectius i modes d'optimització](../reference/targets.md).

## Un fitxer de sortida per a diversos objectius

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Causa: `-o` dona nom a un sol fitxer. Diversos objectius necessiten un fitxer cadascun.

Solució: elimina `-o`, o executa `luna build` una vegada per a cada objectiu amb el seu propi `-o`.

## No hi ha on posar la memòria cau

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Causa: `luna build` guarda la seva memòria cau en un directori. Usa `LUNA_CACHE_DIR`, després `XDG_CACHE_HOME`, després `HOME`. Cap d'aquestes no està definida en un entorn buit, com `env -i`.

Solució: defineix `HOME`, o defineix `LUNA_CACHE_DIR` amb un directori on puguis escriure. Vegeu [Variables d'entorn](../reference/environment.md).

## No es troben proves

```text
no tests found
```

Causa: cap fitxer del directori es diu `test_*.lua` o `*_test.lua`. En aquest cas luna surt amb `0`, de manera que una comprovació en un script no falla.

Solució: anomena els fitxers de prova `*_test.lua`, o dona un fitxer directament a `luna test`: `luna test tests/greet_test.lua`.

## Un fitxer de prova no existeix

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Causa: el camí que has donat a `luna test` no existeix.

Solució: revisa el camí. Un camí relatiu comença al directori actual.

## Falla una prova

```text
sample_test.lua (0.10 s)
  ✗ adds
      sample_test.lua:2: expected 3, got 2
  ✓ works

failures:
  sample_test.lua › adds
      sample_test.lua:2: expected 3, got 2
  = note: `luna --explain E0801`

2 test(s) in 1 file(s): 1 passed, 1 failed (0.1 s)
```

Causa: una aserció no es compleix, o la prova ha llançat un error. La línia és la de l'aserció. El missatge diu què s'esperava i què ha arribat.

Solució: corregeix el codi, o el valor esperat si l'expectativa és incorrecta. El codi `E0801` l'explica `luna --explain E0801`.

## El formatador canviaria un fitxer

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Causa: `luna fmt --check` compara cada fitxer amb el seu text formatat. Esmenta els fitxers que difereixen i surt amb `1`.

Solució: executa `luna fmt` sense `--check`, que escriu el text formatat. Després executa de nou `luna fmt --check`.

## Error d'execució amb un traçat

Un script que falla imprimeix l'error amb el seu codi, i després un traçat. El traçat llista les línies que s'estaven executant, la darrera primer. Vegeu [Codis d'error i de lint](../reference/codes.md) per al codi.

## Vegeu també

- [L'ordre luna](../reference/cli.md): cada ordre i opció.
- [Codis d'error i de lint](../reference/codes.md): el significat de cada codi.
