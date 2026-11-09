---
title: Calculează hash-uri pentru parole și criptează date
order: 220
---

# Calculează hash-uri pentru parole și criptează date

Luna are criptografia bibliotecii sale standard în trei module: [`@std.password`] stochează parole, [`@std.crypto`] calculează hash-uri, semnează și criptează date, iar [`@std.random`] creează valori pe care un atacator nu le poate ghici. Folosește funcțiile din acest ghid și nu scrie niciodată propriul cifru sau propriul hash pentru parole.

## Stochează o parolă

[`password.hash`] face un hash Argon2id dintr-o parolă. Adaugă un salt aleator, deci aceeași parolă dă un hash diferit de fiecare dată. Stochează hash-ul, niciodată parola. [`password.verify`] verifică o parolă față de hash-ul stocat:

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

Un hash făcut de o versiune mai veche, sau cu setări mai slabe, trebuie înlocuit după următoarea verificare reușită. [`password.needs_rehash`] îți spune când.

## Calculează hash-uri pentru date

[`crypto.hash`] returnează digestul unor date ca text hexazecimal cu litere mici. [`crypto.sha256`] face același lucru, cu algoritmul scris în numele ei:

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

Digestul unui fișier mare se calculează pe bucăți cu [`crypto.hasher`]. Apelează `update` pentru fiecare bucată, apoi `digest` o singură dată. Digestul bucăților este egal cu digestul întregului.

## Semnează date cu o cheie

[`crypto.hmac`] face un cod de mesaj dintr-o cheie secretă. Oricine are cheia îl poate verifica, iar nimeni altcineva nu îl poate face. Compară două coduri cu [`crypto.equal`], care durează același timp indiferent dacă codurile diferă devreme sau târziu:

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Criptează și decriptează date

[`crypto.chacha20_poly1305`] criptează date cu o cheie de 32 de octeți. Funcția lui `seal` alege un nonce aleator și returnează datele criptate împreună cu el. `open` decriptează datele și eșuează când datele au fost modificate:

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Creează cheia o singură dată și stochează-o într-un loc sigur. Nu refolosi niciodată un nonce cu aceeași cheie: `seal` face un nonce nou de fiecare dată, deci nu trebuie să le gestionezi tu.

## Creează token-uri aleatorii

[`random.secure`] este un generator bazat pe sursa de aleatoriu a sistemului. [`crypto.random`] returnează octeți aleatorii brut, iar [`uuid.v4`] returnează un identificator aleator:

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Folosește aceste valori pentru token-uri, chei și identificatori de sesiune. Folosește [`@std.random`] pentru valorile unei simulări sau ale unui test, unde aceeași sămânță trebuie să dea aceleași numere: [`random.new`] primește o sămânță.

## Ține cheile în afara codului

Citește o cheie din mediu, sau dintr-un fișier care nu este în depozit, cu [`env.get`]. Nu pune o cheie în sursă, într-un test sau într-un binar:

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## Ce poate merge greșit

- [`password.verify`] returnează `nil`, un mesaj și un cod când textul stocat nu este un hash pe care îl cunoaște luna. Tratează asta ca pe un eșec și nu accepta parola.
- `crypto.chacha20_poly1305.open` returnează `nil` când datele au fost modificate sau cheia este greșită. Nu folosi datele pe care nu le-a putut decripta.
- O cheie de lungime greșită ridică o eroare. Verifică lungimea unei chei acolo unde o creezi.

## Vezi și

- [Citește fișierele de configurare](settings.md): citirea cheilor din configurare.
- [Servește HTTP](server.md): cookie-urile și sesiunile unei aplicații web.
