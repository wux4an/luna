---
title: Provar codi al REPL
order: 5
---

# Provar codi al REPL

El REPL és on escrius Lua i en veus els resultats a l'instant. Fes-lo servir per provar una idea, explorar una funció de [`@std.fs`] o carregar els mòduls del teu projecte i cridar-los. `luna -e` i `luna -` executen codi que no és en un fitxer.

## Iniciar-lo

Executa `luna repl`. Executar `luna` sol, en un terminal, és el mateix.

```sh
luna repl
```

En un terminal amb colors, luna et rep amb una placa, i la lluna del dia és al seu marc. Un terminal estret, o sense colors, rep una sola línia. `luna repl -q` comença sense benvinguda i acaba sense comiat.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Llegeix un fitxer sencer i en retorna el contingut com a bytes.
```

## Escriure codi

- **Una expressió mostra el seu valor.** `x = 1` no imprimeix res i `x` imprimeix `1`. Diversos valors se separen amb tabuladors, com fa `print`.
- **Una sentència sense acabar continua a la línia següent.** El prompt `…` se sagna segons els blocs oberts. Prem `Alt-Enter` per afegir una línia a una entrada que ja és completa. Una línia buida després d'una entrada oberta l'executa, i es mostra l'error.
- **Un `local` de nivell superior continua viu.** `local fs = require("@std.fs")` en una línia, `fs.read` a la següent. Es diferencia de Lua en un punt: un nom declarat un altre cop (`local x = 1`, després `local x = 2`) és una sola variable, així que una funció que va usar la primera `x` veu la segona.
- **`_` guarda l'últim resultat.** `_1`, `_2` i els altres guarden cadascun dels seus valors.
- **Una llista de registres és una taula** quan cap al terminal.
- **Un error es mostra com luna els mostra tots**, amb el seu codi i el traceback només del teu codi. La sessió continua.

Ctrl-C esborra l'entrada; amb l'entrada buida, surt del REPL, com Ctrl-D. Mentre corre codi, l'atura i imprimeix `interrupted`; el que ha corregut abans es queda. El codi encallat dins d'una sola funció de C no arriba mai a un punt on luna el pugui aturar: prem Ctrl-C dues vegades en un segon i el REPL acaba.

## Tecles

| Tecla | Fa |
|---|---|
| Fletxes, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | moure per caràcter, a l'inici i al final de la línia, per paraula |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | tallar una paraula, fins a l'inici, fins al final, i enganxar |
| `Amunt`, `Avall` | recórrer l'historial pel que has escrit |
| `Ctrl-R` | cercar a l'historial |
| `Tab` | completar un nom |
| `Ctrl-L` | netejar la pantalla |
| `Ctrl-C` | esborra l'entrada; amb l'entrada buida, surt |
| `Ctrl-D` | sortir, amb l'entrada buida |

L'historial es guarda a `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), llegible només per tu. Una entrada que comença amb un espai no es guarda.

## Completar noms

`Tab` completa el que existeix de debò: els noms de la teva sessió, els camps d'un valor (`string.fo` passa a `string.format`) i, dins de `require("…")`, els mòduls de [`@std`] i del teu projecte. luna llegeix els noms sense cridar cap funció teva.

Un candidat s'insereix. Amb diversos, luna insereix el que tenen en comú i mostra un menú sota la línia. `Tab` i les fletxes s'hi mouen, `Enter` pren el nom i `Escape` el tanca. El menú diu què és el nom seleccionat i, quan luna ho sap, el seu resum.

Dins d'una crida a una funció documentada, una pista atenuada després de la línia mostra la seva signatura: `fs.read(` mostra `@std.fs.read(path)`. La documentació es construeix en segon pla la primera vegada que es demana, així que el prompt mai no espera.

## Comandes

Una línia que comença amb `:` és una comanda del REPL.

| Comanda | Fa |
|---|---|
| `:help` | les tecles i les comandes |
| `:doc <nom>` | la documentació d'un nom, com la mostra `luna doc`: `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <fitxer>` | executa un fitxer a la sessió: els seus globals passen a ser de la sessió, els seus locals continuen sent seus |
| `:reload [mòdul]` | oblida un mòdul, o tots els del projecte que són carregats, perquè el proper `require` l'executi de nou |
| `:reset` | torna a començar amb una sessió nova |
| `:clear` | neteja la pantalla |
| `:quit` | surt |

## Tasques

Una tasca que [`@std.async`] ha iniciat continua corrent mentre escrius, i el que imprimeix apareix sobre el prompt. Una expressió el valor de la qual és una tasca s'espera, i se'n imprimeixen els resultats:

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Assigna la tasca per conservar-la sense esperar: `t = async.spawn(…)`.

## En un projecte

Iniciat dins d'un projecte (un directori amb `Luna.toml`, o sota un), el REPL troba els mòduls com ho fa `luna run`: el directori de l'entrada, el seu `lib/`, les biblioteques de `Luna.lock` i els mòduls que genera `build.lua`. L'entrada en si no s'executa.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

Després de canviar un fitxer, `:reload` l'executa de nou al proper `require`. Un projecte que construeix mòduls en C amb `build.lua` rep un avís: luna no carrega objectes compartits, així que aquests mòduls no es poden requerir al REPL. Executa el codi en un programa que els enllaci, amb `luna run` o `luna test`.

## En una canonada

Quan la seva entrada no és un terminal, `luna repl` llegeix una entrada cada cop i escriu els resultats sense colors, sense edició i sense prompt. Així l'usen els scripts i els agents:

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

Acaba amb estat 0, o 1 si l'última entrada ha fallat.

Una primera línia que comença amb `#!` se salta. Una expressió el valor de la qual és una tasca s'espera, i una tasca que mai no acaba deixa la sessió esperant: assigna-la (`t = async.spawn(…)`) per deixar-la córrer, o dona a cada entrada un límit de temps amb `luna repl --timeout 5`. El que una entrada imprimeix s'escriu abans de llegir la següent.

## Executar codi sense fitxer

`luna -e` executa el codi que el segueix, com el `-c` de Python. Els arguments següents són a `arg` i `...`:

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` executa el programa que llegeix de l'entrada estàndard:

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` fa el mateix i accepta els flags de `luna run`.

Tots dos s'executen com `luna run` executa un fitxer: els mateixos mòduls, els mateixos codis de sortida, i les tasques de [`@std.async`] s'esperen al final. No executen `build.lua`.

## Executar codi en una caixa

El REPL executa el teu codi en una caixa de [`@std.sandbox`], i els teus programes poden fer el mateix. Una caixa és un estat de Lua propi, amb els seus globals, els seus mòduls i la seva memòria, i es pot limitar en temps i en instruccions:

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

Un límit es comprova entre instruccions. Una sola crida llarga a una funció de C, com un patró de Lua que retrocedeix sense fi, només s'assoleix quan torna.
