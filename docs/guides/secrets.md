---
title: Hash passwords and encrypt data
order: 220
---

# Hash passwords and encrypt data

Luna has the cryptography of its standard library in three modules: [`@std.password`] stores passwords, [`@std.crypto`] hashes, signs and encrypts data, and [`@std.random`] makes values that an attacker cannot guess. Use the functions of this guide, and never write your own cipher or your own password hash.

## Store a password

[`password.hash`] makes an Argon2id hash of a password. It adds a random salt, so the same password gives a different hash each time. Store the hash, never the password. [`password.verify`] checks a password against the stored hash:

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

A hash made by an older version, or with weaker settings, should be replaced after the next successful check. [`password.needs_rehash`] tells you when.

## Hash data

[`crypto.hash`] returns the digest of some data as lowercase hexadecimal text. [`crypto.sha256`] is the same with the algorithm written in its name:

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

A digest of a file that is large is computed in parts with [`crypto.hasher`]. Call `update` for each part, then `digest` once. The digest of the parts equals the digest of the whole.

## Sign data with a key

[`crypto.hmac`] makes a message code from a secret key. Anyone with the key can check it, and nobody else can make it. Compare two codes with [`crypto.equal`], which takes the same time whether the codes differ early or late:

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Encrypt and decrypt data

[`crypto.chacha20_poly1305`] encrypts data with a 32-byte key. Its `seal` function picks a random nonce and returns the encrypted data with it. `open` decrypts the data, and it fails when the data was changed:

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Create the key once, and store it in a secret place. Never reuse a nonce with the same key: `seal` makes a fresh nonce each time, so you need not manage them.

## Make random tokens

[`random.secure`] is a generator backed by the system's random source. [`crypto.random`] returns raw random bytes, and [`uuid.v4`] returns a random identifier:

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Use these values for tokens, keys and session identifiers. Use [`@std.random`] for the values of a simulation or a test, where the same seed must give the same numbers: [`random.new`] takes a seed.

## Keep keys out of the code

Read a key from the environment, or from a file that is not in the repository, with [`env.get`]. Do not put a key in the source, in a test or in a binary:

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## What can go wrong

- [`password.verify`] returns `nil`, a message and a code when the stored text is not a hash that luna knows. Treat that as a failure, and do not accept the password.
- `crypto.chacha20_poly1305.open` returns `nil` when the data was changed or the key is wrong. Do not use the data that it did not decrypt.
- A key of the wrong length raises an error. Check the length of a key where you create it.

## See also

- [Read configuration files](settings.md): reading the keys from configuration.
- [Serve HTTP](server.md): the cookies and sessions of a web application.
