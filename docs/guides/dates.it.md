---
title: Lavora con date e fusi orari
order: 210
---

# Lavora con date e fusi orari

[`@std.datetime`] analizza, formatta e converte date e orari, con i fusi orari del database IANA che luna include. [`@std.time`] fornisce l'ora corrente e le durate di un programma. Un data-ora che ha un fuso orario conserva il suo fuso, quindi una conversione in un altro fuso dà lo stesso istante in quel fuso.

## Analizza una data e un orario

[`datetime.parse`] legge il testo ISO 8601 e RFC 3339. Un testo senza offset è un data-ora locale. Passa `zone` per dire in quale fuso si trova:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

L'offset `-04:00` è l'offset dell'ora legale di New York in quella data. Luna lo sceglie dal fuso, non dal testo.

## Converti in un altro fuso

`value:to_zone` restituisce lo stesso istante in un altro fuso. Il risultato di `value:format` mostra l'offset di quel fuso:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Formatta con un formato

`value:format` prende un formato, cioè una stringa di direttive `strftime` come `%Y`, `%m` e `%d`:

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

Per leggere una data con un formato, passa il formato a [`datetime.parse`] come `layout`:

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Aggiungi e confronta

`value:add` sposta una data di anni, mesi, settimane, giorni, ore, minuti o secondi. `value:diff` dà la differenza tra due valori:

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

Quando il giorno non esiste nel mese di destinazione, il risultato è l'ultimo giorno di quel mese. Aggiungere un mese al 31 gennaio 2026 dà il 28 febbraio 2026.

## Leggi un timestamp Unix

[`datetime.from_timestamp`] trasforma i secondi dal 1970 in un valore in un fuso, e `value:timestamp` trasforma un valore di nuovo in secondi:

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Scrivi le durate

[`time.format_duration`] scrive un numero di secondi come testo, e [`time.parse_duration`] legge quel testo di nuovo:

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Ottieni l'ora corrente

[`time.now`] restituisce l'ora corrente in secondi dal 1970, con la frazione. [`datetime.now`] restituisce il data-ora corrente in un fuso. Entrambi cambiano a ogni chiamata, quindi i test li verificano su un intervallo, non su un valore:

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## Cosa può andare storto

- `nil`, un messaggio e il codice `invalid`: il testo non è una data o un orario nelle forme che [`datetime.parse`] accetta. Usa `layout` per le altre forme.
- Un nome di fuso sconosciuto dà un errore. Controlla la grafia in [`datetime.zones`].
- Un orario locale che non esiste, come le 02:30 del 2026-03-08 a New York, passa avanti alle 03:30, con l'offset `-04:00`. Indica un fuso e controlla il risultato quando cambiano gli orologi.

## Vedi anche

- [Leggi i file di configurazione](settings.md): date nei file TOML e YAML.
- [`@std.time`]: l'orologio e le durate di un programma.
