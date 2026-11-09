---
title: Costruisci un programma vero
order: 30
---

# Costruisci un programma vero

Ogni progetto di questa sezione è un programma completo. Ognuno combina più moduli standard, verifica il proprio codice e compila un binario.

1. [Un comando todo](todo.md) conserva un elenco in un file. Usa [`@std.cli`], [`@std.fs`] e [`@std.json`], e ha un test per la memorizzazione.
2. [Un accorciatore di link](shortener.md) è un server web con un database. Usa [`@std.http`] e [`@std.sql`]. I suoi test girano senza rete, e compila per un server arm64.
3. [Un riepilogo di log](digest.md) è uno script che legge un log di accessi web e scrive un rapporto. Usa [`@std.regex`], [`@std.datetime`], [`@std.csv`] e [`@std.template`], e non ha bisogno di un progetto.

Completa prima [Il tuo primo progetto](../start/project.md). I progetti usano `luna init`, `luna run`, `luna test` e `luna build` senza spiegarli.
