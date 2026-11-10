---
title: Configura un progetto
order: 70
---

# Configura un progetto

Un progetto tiene le sue impostazioni in `Luna.toml`, nella sua radice. Luna legge il file per ogni comando del progetto. Questa guida mostra come impostare il punto di ingresso, l'uscita e i target, e dove sono descritte le altre impostazioni.

## Imposta il punto di ingresso e l'uscita

`[build]` imposta il programma che usano `luna build` e `luna run`. `entry` è lo script, e `output` è la directory dei binari:

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

Con questo file, `luna run` esegue `src/app.lua`, e `luna build` scrive `out/greeter`. I percorsi sono relativi al progetto e non possono uscirne.

## Compila per più target

`targets` elenca i target per cui `luna build` compila. Ogni target produce un binario, con il nome del pacchetto, il sistema operativo e la CPU:

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Eseguire `luna build` in questo progetto scrive due binari in `dist`:

```text
built dist/greeter-linux-amd64 (linux/amd64, speed) 266 KB in 0.6 s
  lua: src/main.lua + 1 module
built dist/greeter-linux-arm64 (linux/arm64, speed) 270 KB in 0.2 s
  lua: src/main.lua + 1 module
```

I flag di `luna build` sostituiscono queste impostazioni. Per esempio, `luna build -t linux/rv64` compila per un solo target. Vedi [Compila per un'altra CPU](cross.md).

## Scegli l'ottimizzazione

`optimize` accetta `speed` (il default), `size` o `debug`:

```toml
[build]
optimize = "size"
```

Vedi [Rendi un binario più piccolo](size.md) per l'effetto di ogni valore.

## Imposta i test

`[test]` imposta dove `luna test` cerca i file, quanto a lungo può durare ogni file, e quanti ne girano nello stesso momento:

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

Vedi [Organizza e filtra i test](tests.md).

## Imposta lint, formato e documentazione

`[lint]` imposta i livelli dei lint. `[fmt]` imposta lo stile di `luna fmt`. `[doc]` imposta il sito che `luna doc` costruisce. Ognuno ha la sua guida: [Configura il linter](lint.md), [Formatta il codice](format.md) e [Documenta il codice](document.md).

## Controlla il file

Luna rifiuta un file con una chiave sconosciuta o un valore sbagliato prima che un comando giri. Il messaggio indica la chiave e il suo codice. Per esempio, una chiave scritta male dà `E0602`. Vedi [Risoluzione dei problemi](../help/troubleshooting.md) e [Luna.toml](../reference/toml.md) per ogni tabella e chiave.

## Vedi anche

- [Luna.toml](../reference/toml.md): ogni tabella e chiave, con il suo tipo e il suo default.
- [Il comando luna](../reference/cli.md): i flag che sostituiscono queste impostazioni.
