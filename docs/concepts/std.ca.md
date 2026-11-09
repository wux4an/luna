---
title: La biblioteca estàndard
order: 40
---

# La biblioteca estàndard

`@std` és la biblioteca estàndard de luna. Té mòduls per a fitxers, processos, text i formats de dades, temps, xarxa, HTTP, bases de dades, concurrència, criptografia i programes de línia d'ordres. Carregues un mòdul amb `require("@std.json")`. L'àlies `std.json` carrega la mateixa taula, de manera que els dos noms funcionen.

Tres decisions donen forma a la biblioteca, i la resta d'aquesta pàgina les explica.

## Una sola convenció d'errors

Una funció que pot fallar per una raó normal retorna tres valors: `nil`, un missatge per a les persones i un codi per als programes. El codi és una cadena curta que mai no canvia de significat. El teu programa es bifurca segons el codi, i et mostra el missatge a tu o a la persona que l'executa:

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

Els codis que retornen els mòduls surten d'una sola llista. Els més habituals són aquests:

| Codi | Significat |
|---|---|
| `not_found` | Un fitxer, un directori, un programa o un procés no existeix. |
| `exists` | La cosa que vas demanar crear ja hi és. |
| `permission` | El sistema no permet l'operació. |
| `invalid` | L'entrada està mal formada, per exemple un text JSON o una data. |
| `timeout` | S'ha arribat a un límit de temps. |
| `limit` | L'entrada o la sortida ha superat un límit que la funció fa complir. |
| `closed` | L'entrada s'ha acabat abans que la funció tingués el que necessitava. |
| `io` | Qualsevol altre error del sistema. |

Un argument incorrecte és un error al teu programa, no una situació que s'ha de gestionar. Una funció amb un argument incorrecte, com un nombre on hi hauria d'anar un camí, llança un error en la crida. L'error esmenta la línia de qui fa la crida.

Els iteradors segueixen la mateixa regla. Un iterador que no pot retornar `nil` sense acabar el seu bucle retorna l'error com un element. Cada mòdul diu com informen els seus iteradors dels errors.

## Cada mòdul documenta les seves funcions amb exemples

Cada funció de `@std` té una entrada de referència amb un exemple, i cada exemple s'executa com una prova. Les proves comproven la documentació i també el codi: quan un exemple deixa de ser cert, la seva prova falla. Llegeix una entrada al terminal amb `luna doc @std.json.decode`.

## Només el que uses entra en un binari

Un binari conté els mòduls estàndard que requereix el seu programa, i cap altre. Luna els llista a l'informe de compilació, tal com mostra [Una ordre per a tasques pendents](../projects/todo.md). Un mòdul porta amb ell els mòduls de què depèn, de manera que l'informe pot llistar més mòduls dels que el programa esmenta.

Alguns mòduls són mixtos: una API de Lua sobre un nucli natiu escrit en C. Tu només veus l'API de Lua. El nucli de C s'enllaça quan un mòdul el necessita, i es compila per a cada objectiu.

## Per què una sola convenció

Cada mòdul falla de la mateixa manera, de manera que aprens la convenció una sola vegada. L'alternativa és que cada mòdul inventi els seus propis errors, amb excepcions en alguns llocs i `nil` en altres. Llavors cal llegir el codi font de cada mòdul per saber què pot passar. Amb una sola convenció, `assert` converteix qualsevol fallada en un error quan no vols gestionar-la, tal com mostra [Errors](../tour/errors.md).

Vegeu també: [Codis d'error](errors.md) per als codis que imprimeix luna, i la [biblioteca estàndard](../std/index.md) per a tots els mòduls.
