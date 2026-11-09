---
title: Seguretat
order: 100
---

# Seguretat

Aquests mòduls mantenen les contrasenyes i les dades segures. Useu-los en lloc del vostre propi codi per a cadascuna d'aquestes tasques.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.password`] | Resum de contrasenyes amb Argon2id, i comprovacions de resums bcrypt. |
| [`@std.crypto`] | Resums, HMAC, claus, signatures, xifrat i derivació de claus. |
| [`@std.hash`] | Funcions de dispersió ràpides com CRC-32 i xxHash. No són per a contrasenyes ni secrets. |
| [`@std.tls`] | Connexions i servidors TLS, amb certificats. |

Useu [`@std.hash`] només per a sumes de verificació i taules. Una suma de verificació mostra que les dades han canviat per accident. No aturen un atacant, i [`@std.crypto`] té els resums que sí ho fan.

## Vegeu també

- [Xifrar contrasenyes i xifrar dades](../guides/secrets.md): els mòduls de seguretat a la pràctica.
