---
title: Configura el linter
order: 40
---

# Configura el linter

`luna lint` revisa el codi Lua per detectar errors, equivocacions i estil. Cada troballa té un codi, un nom, un grup i un nivell. El nivell decideix si la troballa és un error, un avís o silenciosa. Aquesta guia mostra com llegir les troballes, canviar-ne els nivells i corregir el que luna pot corregir.

## Executa el linter

Executa `luna lint` en un projecte (un directori amb un `Luna.toml`, o dins d'un) per revisar-ne els fitxers. Fora d'un projecte, `luna lint` sense camins falla amb l'error `E0612`; indica els fitxers o directoris a revisar. Dona-li un camí per revisar només aquest fitxer o directori:

```sh
luna lint
luna lint src/typo.lua
```

Aquest fitxer té un camp mal escrit, `raed` en lloc de `read`:

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

La sortida per defecte mostra el codi, la línia del codi i una nota amb el nom i el grup:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

L'opció `--format short` escriu una línia per a cada troballa. És útil als editors i als scripts:

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Fes servir `luna --explain` amb el codi o el nom per llegir què vol dir el lint i com corregir-lo. Per exemple, `luna --explain L1002` i `luna --explain undefined-field` expliquen el mateix lint.

## Canvia el nivell per a una execució

Cada opció accepta un codi, un nom o un grup:

- `-A` (allow) silencia el lint.
- `-W` (warn) el reporta com a avís.
- `-D` (deny) el converteix en error.

`-D warnings` converteix cada avís en error. Fes-lo servir a la CI perquè un avís faci fallar la compilació. Aquest fitxer té una local sense usar:

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

El mateix fitxer amb `-A unused-local` no dona cap sortida:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

El codi de sortida de `luna lint` és `1` quan hi ha un error, i `0` en cas contrari. Els avisos no canvien el codi de sortida, tret que `-D` els converteixi en errors. La sortida per defecte del mateix fitxer mostra l'avís:

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Defineix els nivells a Luna.toml

Defineix els nivells d'un projecte a `[lint.levels]`. Una clau és un codi, un nom o un grup, i el seu valor és `"allow"`, `"warn"` o `"deny"`:

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

Les opcions de la línia d'ordres tenen prioritat sobre `Luna.toml`. Els grups i els seus nivells per defecte són a [Codis d'error i de lint](../reference/codes.md).

## Silencia una línia

Quan una troballa és correcta en una línia, silencia-la amb un comentari just a sobre. Fes servir el nom del lint després dels dos punts:

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

Amb el comentari, `luna lint` no informa de res per a aquest fitxer:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Corregeix el que luna pot corregir

`luna lint --fix` aplica les correccions que són segures. Després informa del que queda. Per exemple, treu `= nil` d'una local que comença sense valor, i converteix `not (x == 2)` en `x ~= 2`. Abans de la correcció, el fitxer era:

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Després de la correcció, el fitxer diu:

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Atura una compilació per un error

`luna build` executa el linter abans de compilar un programa. Una troballa amb el nivell `deny` atura la compilació, i la compilació l'informa amb el codi `E0412`:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Corregeix la troballa, o compila amb `--no-lint` quan hagis de compilar el programa igualment. Igual passa amb `luna run` i `luna test`: després d'una fallada, mostren la línia d'ajuda del linter, i `--no-lint` ho desactiva.

## Salta fitxers

Afegeix patrons glob a `exclude` a `[lint]` per saltar fitxers i directoris. Els patrons són relatius al projecte:

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` enumera els noms globals que defineix el projecte. El linter no els informa com a no definits.

## Què pot sortir malament

- `luna lint` no informa de res per a un fitxer que té un problema: comprova que el fitxer és dins dels camins que dones, i que `exclude` no el coincideix.
- El linter necessita un directori de memòria cau. Sense `HOME`, `LUNA_CACHE_DIR` o `XDG_CACHE_HOME`, s'atura amb un error. Vegeu [Variables d'entorn](../reference/environment.md).
- `LUNA_LINT=off` desactiva les comprovacions a `luna build`, `luna run` i `luna test`. `luna lint` continua executant-se.

## Vegeu també

- [Codis d'error i de lint](../reference/codes.md): els grups, els codis i els seus nivells.
- [Luna.toml](../reference/toml.md): la taula `[lint]`.
- [Dona format al codi](format.md): la disposició del codi, que el linter també comprova.
