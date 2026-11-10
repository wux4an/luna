---
title: Fare hash delle password e cifrare i dati
order: 220
---

# Fare hash delle password e cifrare i dati

Luna ha la crittografia della sua libreria standard in tre moduli: [`@std.password`] conserva le password, [`@std.crypto`] calcola hash, firma e cifra i dati, e [`@std.random`] crea valori che un attaccante non può indovinare. Usa le funzioni di questa guida, e non scrivere mai un tuo cifrario o un tuo hash per le password.

## Conservare una password

[`password.hash`] crea un hash Argon2id di una password. Aggiunge un salt casuale, quindi la stessa password dà un hash diverso ogni volta. Conserva l'hash, mai la password. [`password.verify`] controlla una password rispetto all'hash salvato:

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

Un hash creato da una versione precedente, o con impostazioni più deboli, va sostituito dopo la prossima verifica riuscita. [`password.needs_rehash`] ti dice quando.

## Calcolare l'hash dei dati

[`crypto.hash`] restituisce il digest di alcuni dati come testo esadecimale in minuscolo. [`crypto.sha256`] fa lo stesso, con l'algoritmo scritto nel nome:

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

Il digest di un file grande si calcola a parti con [`crypto.hasher`]. Chiama `update` per ogni parte, poi `digest` una volta sola. Il digest delle parti è uguale al digest dell'intero.

## Firmare dati con una chiave

[`crypto.hmac`] crea un codice di messaggio a partire da una chiave segreta. Chi ha la chiave può verificarlo, e nessun altro può crearlo. Confronta due codici con [`crypto.equal`], che impiega lo stesso tempo sia se i codici differiscono all'inizio sia se differiscono alla fine:

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Cifrare e decifrare dati

[`crypto.chacha20_poly1305`] cifra i dati con una chiave di 32 byte. La sua funzione `seal` sceglie un nonce casuale e restituisce i dati cifrati insieme ad esso. `open` decifra i dati, e fallisce se i dati sono stati modificati:

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Crea la chiave una sola volta, e conservala in un luogo sicuro. Non riusare mai un nonce con la stessa chiave: `seal` crea un nonce nuovo ogni volta, quindi non devi gestirli tu.

## Creare token casuali

[`random.secure`] è un generatore basato sulla sorgente casuale del sistema. [`crypto.random`] restituisce byte casuali grezzi, e [`uuid.v4`] restituisce un identificatore casuale:

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Usa questi valori per token, chiavi e identificatori di sessione. Usa [`@std.random`] per i valori di una simulazione o di un test, dove lo stesso seme deve dare gli stessi numeri: [`random.new`] accetta un seme.

## Tenere le chiavi fuori dal codice

Leggi una chiave dall'ambiente, o da un file che non è nel repository, con [`env.get`]. Non mettere una chiave nel sorgente, in un test o in un binario:

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## Cosa può andare storto

- [`password.verify`] restituisce `nil`, un messaggio e un codice quando il testo salvato non è un hash che luna riconosce. Trattalo come un fallimento, e non accettare la password.
- `crypto.chacha20_poly1305.open` restituisce `nil` quando i dati sono stati modificati o la chiave è sbagliata. Non usare i dati che non ha decifrato.
- Una chiave di lunghezza sbagliata solleva un errore. Controlla la lunghezza di una chiave dove la crei.

## Vedi anche

- [Leggere i file di configurazione](settings.md): leggere le chiavi dalla configurazione.
- [Servire HTTP](server.md): i cookie e le sessioni di un'applicazione web.
