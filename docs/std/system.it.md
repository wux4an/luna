---
title: File e sistema
order: 10
---

# File e sistema

Questi moduli lavorano con i percorsi, i file, l'ambiente e i processi della macchina. Sono quelli di cui un programma ha bisogno per primi: la maggior parte degli strumenti a riga di comando usa tutti questi.

| Modulo | A cosa serve |
|---|---|
| [`@std.path`] | Unisce, divide e pulisce i percorsi come testo. Non legge il disco. |
| [`@std.fs`] | Legge, scrive, elenca, copia e osserva file e directory. |
| [`@std.env`] | Legge e imposta le variabili d'ambiente, e trova le directory di home, cache, configurazione e file temporanei. |
| [`@std.process`] | Esegue altri programmi, legge il loro output e comunica con essi mentre girano. |
| [`@std.time`] | L'ora attuale, l'orologio monotono, le durate e la pausa. |
| [`@std.signal`] | Gestisce i segnali che il sistema invia, come `INT` da Ctrl-C. |
| [`@std.tty`] | Terminali: colori, cursore, dimensione dello schermo e tasti che una persona preme. |

Ogni funzione che può fallire restituisce `nil`, un messaggio e un codice. [`fs.exists`] segue i link, quindi è falso per un link rotto.

## Vedi anche

- [Leggi, scrivi e osserva i file](../guides/files.md): i file in pratica.
- [Esegui altri programmi](../guides/processes.md): i processi in pratica.
- [Riavvia a ogni salvataggio](../guides/watch.md): il watcher di `luna run --watch`.
