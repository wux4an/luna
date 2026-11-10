---
title: Chiama un'API HTTP
order: 160
---

# Chiama un'API HTTP

[`@std.http.client`] invia richieste e legge le risposte. `client.fetch` invia una richiesta con un client di default. `client.new` crea un client che mantiene le sue impostazioni, come l'URL di base e le intestazioni, per molte richieste. Gli esempi qui sotto chiamano `api.example.com`, che richiede una rete, quindi non vengono eseguiti nei test.

## Ottieni una risorsa

Chiama `client.fetch` con un URL. Restituisce una risposta, oppure `nil`, un messaggio e un codice. Uno stato 404 o 500 è comunque una risposta, quindi controlla `ok` prima di leggere il corpo:

```lua no-run
local client = require("@std.http.client")

local res, message, code = client.fetch("https://api.example.com/users/1")
if not res then
  error(message .. " (" .. code .. ")")
end
if res.ok then
  print(res:json().name)
else
  print("status " .. res.status)
end
```

`res:json()` decodifica il corpo con [`@std.json`]. Usa `res:text()` per il corpo come testo.

## Invia JSON

Passa il valore in `json`. Il client imposta il tipo del contenuto e codifica il valore come JSON. L'opzione `method` imposta il verbo:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Aggiungi una stringa di query

Passa i parametri in `query`. Il client li codifica e li aggiunge all'URL:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Tieni le impostazioni in un client

`client.new` restituisce un client con un URL di base, intestazioni e un timeout. Ogni chiamata prende un percorso relativo all'URL di base. Chiudi il client quando non ti serve più:

```lua no-run
local client = require("@std.http.client")

local api = client.new({
  base_url = "https://api.example.com",
  headers = { authorization = "Bearer not-a-real-key" },
  timeout = 10,
})

local res = assert(api:fetch("/users/1"))
print(res.status)
api:close()
```

L'opzione `timeout` è in secondi. Una richiesta che dura più a lungo fallisce con un messaggio e il codice `timeout`.

## Leggi una risposta grande a parti

Una risposta si può leggere a parti, così un corpo grande non deve stare in memoria tutto in una volta. `response:read` restituisce i prossimi `n` byte, e `response:lines` restituisce un iteratore sulle righe:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## Cosa può andare storto

- Un risultato `nil` con un codice, come `timeout`, significa che la richiesta non ha ricevuto risposta. Leggi il messaggio, e controlla l'URL e la rete.
- Uno stato 401 o 403 significa che il server ha rifiutato le credenziali. Controlla la chiave, e non scriverla nel codice: leggila da [`@std.env`].
- Una risposta con `ok` impostato a `false` non è un errore del client. Controlla lo stato e il corpo.

## Vedi anche

- [Servi HTTP](server.md): rispondere alle richieste che un client invia.
- [Leggi i file di configurazione](settings.md): leggere l'URL di base e le chiavi dalla configurazione.
