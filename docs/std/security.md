---
title: Security
order: 100
---

# Security

These modules keep passwords and data safe. Use them instead of your own code for each of these jobs.

| Module | What it is for |
|---|---|
| [`@std.password`] | Password hashing with Argon2id, and checks of bcrypt hashes. |
| [`@std.crypto`] | Digests, HMAC, keys, signatures, encryption and key derivation. |
| [`@std.hash`] | Fast hashes such as CRC-32 and xxHash. They are not for passwords or secrets. |
| [`@std.tls`] | TLS connections and servers, with certificates. |

Use [`@std.hash`] only for checksums and tables. A checksum shows that data changed by accident. It does not stop an attacker, and [`@std.crypto`] has the digests that do.

## See also

- [Hash passwords and encrypt data](../guides/secrets.md): the security modules in practice.
