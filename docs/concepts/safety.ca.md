---
title: Valors segurs per defecte
order: 70
---

# Valors segurs per defecte

La biblioteca estàndard tria el comportament segur quan no dius el contrari. Cada valor per defecte protegeix contra un error habitual: pèrdua de dades, memòria esgotada per una entrada hostil, o un programa que espera per sempre. Pots canviar la majoria amb una opció, i cada mòdul ho diu a la seva pàgina. Un canvi al codi es veu, de manera que un lector veu la decisió.

## Refusa esborrar sense una condició

[`@std.sql`] es nega a esborrar o actualitzar una taula sencera per accident. Un esborrat necessita una condició, o el `all_rows()` explícit per a tota la taula:

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Escriu els fitxers de cop

El `write` de [`@std.fs`] amb `atomic = true` escriu un fitxer temporal i el reanomena sobre l'antic. Un lector veu el fitxer antic o el reemplaçament complet. Mai no veu la meitat del reemplaçament, encara que el programa s'aturi enmig.

## Limita el que produeix la descompressió

[`@std.compress`] atura la descompressió als 64 MiB, tret que passis `max`. Un fitxer comprimit petit pot ocupar gigabytes una vegada descomprimit. El límit evita que un fitxer així consumeixi tota la memòria.

## Limita el que pot enviar una petició

[`@std.http.server`] llegeix com a molt 64 KiB de capçaleres de petició, i un cos de petició de com a molt 4 MiB. Fixa `body_limit` a `server.app` per canviar el límit del cos.

[`@std.net`] atura una línia de més de 64 KiB, i retorna el codi `too_long` en lloc de continuar llegint.

## Atura una expressió regular que retrocedeix massa

Amb `match_limit` fixat, [`@std.regex`] atura una coincidència que necessita massa feina, i retorna el codi `limit`. Fixa-la quan el patró s'executa sobre un text que ve de fora.

## Espera una base de dades bloquejada, i després falla

[`@std.sqlite`] activa les claus foranes i el registre d'escriptura anticipada (write-ahead logging), i espera fins a 5 segons un bloqueig abans de fallar. La seva opció `untrusted` limita el que pot fer el SQL. Usa-la per a SQL o per a un fitxer de base de dades que ve d'un altre lloc.

## Comprova els certificats per defecte

[`@std.tls`] comprova cada certificat i cada nom amb les arrels de confiança del sistema. L'opció `insecure = true` salta les comprovacions, i aleshores el programa escriu un avís a stderr.

## Executa programes sense una shell

[`@std.process`] executa un programa a partir d'una llista d'arguments. Mai no passa els arguments per una shell, de manera que un nom de fitxer amb un espai o un punt i coma no pot executar una altra ordre. La seva opció `timeout` atura el programa i tots els programes que ha iniciat.

## Mantén els fitxers dins del seu directori

[`@std.archive`] es nega a extreure una entrada el camí de la qual surt del directori de destinació, amb `..` o amb un enllaç.

## Per què els valors per defecte protegeixen

L'alternativa és una API que funciona fins que l'entrada és inusual, i després falla d'una manera que no havies previst. Els valors per defecte de luna fallen aviat i diuen per què, amb un codi que pots comprovar. Relaxes un valor per defecte escrivint una opció, i l'opció es queda al codi per al següent lector.

Vegeu també: [Codis d'error](errors.md) per als codis que retornen aquests límits, i [La biblioteca estàndard](std.md) per a la convenció que segueixen.
