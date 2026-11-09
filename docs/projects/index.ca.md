---
title: Construeix un programa real
order: 30
---

# Construeix un programa real

Cada projecte d'aquesta secció és un programa complet. Cadascun combina diversos mòduls estàndard, prova el seu codi i compila un binari.

1. [Una ordre per a tasques pendents](todo.md) guarda una llista en un fitxer. Fa servir [`@std.cli`], [`@std.fs`] i [`@std.json`], i té una prova per a l'emmagatzematge.
2. [Un acortador d'enllaços](shortener.md) és un servidor web amb una base de dades. Fa servir [`@std.http`] i [`@std.sql`]. Les seves proves s'executen sense xarxa, i compila per a un servidor arm64.
3. [Un resum de registres](digest.md) és un script que llegeix un registre d'accés web i escriu un informe. Fa servir [`@std.regex`], [`@std.datetime`], [`@std.csv`] i [`@std.template`], i no necessita un projecte.

Acaba primer [El teu primer projecte](../start/project.md). Els projectes fan servir `luna init`, `luna run`, `luna test` i `luna build` sense explicar-los.
