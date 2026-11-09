---
title: Hacher des mots de passe et chiffrer des données
order: 220
---

# Hacher des mots de passe et chiffrer des données

Luna regroupe la cryptographie de sa bibliothèque standard dans trois modules : [`@std.password`] stocke les mots de passe, [`@std.crypto`] calcule des empreintes, signe et chiffre des données, et [`@std.random`] produit des valeurs qu'un attaquant ne peut pas deviner. Utilisez les fonctions de ce guide, et n'écrivez jamais votre propre chiffrement ni votre propre fonction de hachage de mots de passe.

## Stocker un mot de passe

[`password.hash`] calcule un hachage Argon2id d'un mot de passe. Il ajoute un sel aléatoire, donc le même mot de passe donne un hachage différent à chaque fois. Stockez le hachage, jamais le mot de passe. [`password.verify`] vérifie un mot de passe par rapport au hachage stocké :

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

Un hachage produit par une ancienne version, ou avec des réglages plus faibles, doit être remplacé après la prochaine vérification réussie. [`password.needs_rehash`] indique quand.

## Hacher des données

[`crypto.hash`] renvoie l'empreinte de données sous forme de texte hexadécimal en minuscules. [`crypto.sha256`] fait la même chose, avec l'algorithme écrit dans son nom :

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

L'empreinte d'un fichier volumineux se calcule par morceaux avec [`crypto.hasher`]. Appelez `update` pour chaque morceau, puis `digest` une seule fois. L'empreinte des morceaux est égale à l'empreinte du tout.

## Signer des données avec une clé

[`crypto.hmac`] produit un code d'authentification de message à partir d'une clé secrète. Quiconque possède la clé peut le vérifier, et personne d'autre ne peut le produire. Comparez deux codes avec [`crypto.equal`], qui prend le même temps que les codes diffèrent tôt ou tard :

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Chiffrer et déchiffrer des données

[`crypto.chacha20_poly1305`] chiffre des données avec une clé de 32 octets. Sa fonction `seal` choisit un nonce aléatoire et renvoie les données chiffrées avec lui. `open` déchiffre les données, et il échoue quand elles ont été modifiées :

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Créez la clé une seule fois, et stockez-la dans un endroit secret. Ne réutilisez jamais un nonce avec la même clé : `seal` en produit un nouveau à chaque appel, donc vous n'avez pas à les gérer.

## Créer des jetons aléatoires

[`random.secure`] est un générateur adossé à la source aléatoire du système. [`crypto.random`] renvoie des octets aléatoires bruts, et [`uuid.v4`] renvoie un identifiant aléatoire :

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Utilisez ces valeurs pour les jetons, les clés et les identifiants de session. Utilisez [`@std.random`] pour les valeurs d'une simulation ou d'un test, où la même graine doit donner les mêmes nombres : [`random.new`] prend une graine.

## Garder les clés hors du code

Lisez une clé dans l'environnement, ou dans un fichier qui n'est pas dans le dépôt, avec [`env.get`]. Ne mettez pas une clé dans le source, dans un test ni dans un binaire :

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## Ce qui peut mal tourner

- [`password.verify`] renvoie `nil`, un message et un code quand le texte stocké n'est pas un hachage que luna connaît. Traitez-le comme un échec, et n'acceptez pas le mot de passe.
- `crypto.chacha20_poly1305.open` renvoie `nil` quand les données ont été modifiées ou que la clé est fausse. N'utilisez pas les données qu'il n'a pas déchiffrées.
- Une clé de mauvaise longueur lève une erreur. Vérifiez la longueur d'une clé à l'endroit où vous la créez.

## Voir aussi

- [Lire les fichiers de configuration](settings.md) : lire les clés depuis la configuration.
- [Servir du HTTP](server.md) : les cookies et les sessions d'une application web.
