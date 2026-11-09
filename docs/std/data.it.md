---
title: Tabelle e iterazione
order: 40
---

# Tabelle e iterazione

Questi moduli lavorano con i valori che un programma conserva: tabelle, sequenze, iteratori, numeri e identificatori.

| Modulo | A cosa serve |
|---|---|
| [`@std.tablex`] | Funzioni di supporto per le tabelle: copia, unione, filtro, ricerca, conteggio e confronto. |
| [`@std.iter`] | Iteratori su intervalli, stringhe, tabelle e liste, e le loro catene. |
| [`@std.collections`] | Mappe ordinate, insiemi, code, heap, contatori e una cache LRU. |
| [`@std.class`] | Classi con ereditarietà, e controlli della classe di un oggetto. |
| [`@std.math`] | Matematica oltre la libreria math di Lua: limiti, interpolazione e funzioni intere. |
| [`@std.random`] | Numeri casuali: un generatore con seme per i test, e uno sicuro per i segreti. |
| [`@std.uuid`] | UUID, ULID e identificatori ordinati nel tempo. |

Usa prima [`tablex.copy`] per copiare una tabella, così una funzione modifica la propria copia e non la tabella del chiamante.

## Vedi anche

- [Organizza e filtra i test](../guides/tests.md): tabelle di casi nei test.
- [Calcola hash delle password e cifra i dati](../guides/secrets.md): valori casuali che un attaccante non può indovinare.
