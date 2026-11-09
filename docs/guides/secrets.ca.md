---
title: Calcula el hash de contrasenyes i xifra dades
order: 220
---

# Calcula el hash de contrasenyes i xifra dades

Luna té la criptografia de la seva biblioteca estàndard en tres mòduls: [`@std.password`] guarda contrasenyes, [`@std.crypto`] calcula hashes, signa i xifra dades, i [`@std.random`] fa valors que un atacant no pot endevinar. Fes servir les funcions d'aquesta guia, i mai no escriguis el teu propi xifratge ni el teu propi hash de contrasenyes.

## Guarda una contrasenya

[`password.hash`] fa un hash Argon2id d'una contrasenya. Hi afegeix una sal aleatòria, així que la mateixa contrasenya dona un hash diferent cada vegada. Guarda el hash, mai la contrasenya. [`password.verify`] comprova una contrasenya amb el hash guardat:

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

Un hash fet per una versió anterior, o amb una configuració més feble, s'ha de substituir després de la següent verificació correcta. [`password.needs_rehash`] indica quan.

## Calcula el hash de dades

[`crypto.hash`] retorna el resum d'unes dades com a text hexadecimal en minúscules. [`crypto.sha256`] és igual, amb l'algorisme escrit al seu nom:

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

El resum d'un fitxer gran es calcula per parts amb [`crypto.hasher`]. Crida `update` per a cada part, i després `digest` una sola vegada. El resum de les parts és igual al resum del tot.

## Signa dades amb una clau

[`crypto.hmac`] crea un codi de missatge a partir d'una clau secreta. Qualsevol amb la clau el pot comprovar, i ningú més el pot crear. Compara dos codis amb [`crypto.equal`], que triga el mateix temps tant si els codis difereixen d'hora com de tard:

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Xifra i desxifra dades

[`crypto.chacha20_poly1305`] xifra dades amb una clau de 32 bytes. La seva funció `seal` tria un nonce aleatori i retorna les dades xifrades amb ell. `open` les desxifra, i falla quan les dades s'han canviat:

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Crea la clau una sola vegada, i guarda-la en un lloc segur. Mai no reutilitzis un nonce amb la mateixa clau: `seal` en fa un de nou cada vegada, així que no cal que el gestionis.

## Crea testimonis aleatoris

[`random.secure`] és un generador basat en la font aleatòria del sistema. [`crypto.random`] retorna bytes aleatoris en brut, i [`uuid.v4`] retorna un identificador aleatori:

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Fes servir aquests valors per a testimonis, claus i identificadors de sessió. Fes servir [`@std.random`] per als valors d'una simulació o d'una prova, on la mateixa llavor ha de donar els mateixos números: [`random.new`] rep una llavor.

## Mantén les claus fora del codi

Llegeix una clau de l'entorn, o d'un fitxer que no és al repositori, amb [`env.get`]. No posis una clau al codi font, en una prova o en un binari:

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## Què pot sortir malament

- [`password.verify`] retorna `nil`, un missatge i un codi quan el text guardat no és un hash que luna conegui. Tracta-ho com un error, i no acceptis la contrasenya.
- `crypto.chacha20_poly1305.open` retorna `nil` quan les dades s'han canviat o la clau és errònia. No facis servir les dades que no ha desxifrat.
- Una clau de llargada incorrecta genera un error. Comprova la llargada d'una clau on la crees.

## Vegeu també

- [Llegeix fitxers de configuració](settings.md): llegir les claus de la configuració.
- [Serveix HTTP](server.md): les galetes i les sessions d'una aplicació web.
