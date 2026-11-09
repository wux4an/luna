---
title: Costruire programmi
order: 110
---

# Costruire programmi

Questi moduli ti aiutano a costruire programmi completi: le loro righe di comando, il loro output, le loro traduzioni, i loro test, i loro benchmark e i loro file.

| Modulo | A cosa serve |
|---|---|
| [`@std.cli`] | Programmi a riga di comando con flag, comandi, aiuto e richieste. |
| [`@std.log`] | Log con livelli e campi, come testo o JSON. |
| [`@std.color`] | Colori e stili per l'output del terminale. |
| [`@std.tty`] | Terminali: il cursore, la dimensione dello schermo e i tasti che una persona preme. |
| [`@std.i18n`] | Messaggi tradotti, con le forme plurali di ogni lingua. |
| [`@std.test`] | Test con gruppi, casi, snapshot, spie e tempo finto. |
| [`@std.bench`] | Benchmark che riportano il tempo e la frequenza di ogni funzione. |
| [`@std.embed`] | File che `luna build` mette dentro un binario. |
| [`@std.cc`] | Esegue i compilatori C e C++ di luna da uno script sotto `luna run`. |

## Vedi anche

- [Scrivi un'app a riga di comando](../guides/commands.md): `@std.cli` in pratica.
- [Organizza e filtra i test](../guides/tests.md): `@std.test` in pratica.
- [Traduci un programma](../guides/translate.md): `@std.i18n` in pratica.
