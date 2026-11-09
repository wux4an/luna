---
title: Sicurezza
order: 100
---

# Sicurezza

Questi moduli mantengono sicure le password e i dati. Usali al posto di codice tuo per ciascuno di questi compiti.

| Modulo | A cosa serve |
|---|---|
| [`@std.password`] | Hash delle password con Argon2id, e verifica degli hash bcrypt. |
| [`@std.crypto`] | Digest, HMAC, chiavi, firme, cifratura e derivazione di chiavi. |
| [`@std.hash`] | Hash veloci come CRC-32 e xxHash. Non sono per password o segreti. |
| [`@std.tls`] | Connessioni e server TLS, con certificati. |

Usa [`@std.hash`] solo per checksum e tabelle. Un checksum mostra che i dati sono cambiati per errore. Non ferma un attaccante, e [`@std.crypto`] ha i digest che lo fanno.

## Vedi anche

- [Calcola hash delle password e cifra i dati](../guides/secrets.md): i moduli di sicurezza in pratica.
