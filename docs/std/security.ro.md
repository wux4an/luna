---
title: Securitate
order: 100
---

# Securitate

Aceste module păstrează parolele și datele în siguranță. Folosește-le în locul propriului cod pentru fiecare dintre aceste sarcini.

| Modul | Pentru ce este |
|---|---|
| [`@std.password`] | Hash-uri de parolă cu Argon2id și verificări ale hash-urilor bcrypt. |
| [`@std.crypto`] | Digest-uri, HMAC, chei, semnături, criptare și derivarea cheilor. |
| [`@std.hash`] | Hash-uri rapide, precum CRC-32 și xxHash. Nu sunt pentru parole sau secrete. |
| [`@std.tls`] | Conexiuni și servere TLS, cu certificate. |

Folosește [`@std.hash`] doar pentru sume de control și tabele. O sumă de control arată că datele s-au schimbat din greșeală. Nu oprește un atacator, iar [`@std.crypto`] are digest-urile care o fac.

## Vezi și

- [Hash-uiește parole și criptează date](../guides/secrets.md): modulele de securitate în practică.
