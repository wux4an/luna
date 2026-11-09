---
title: Domande
order: 10
---

# Domande

## Che cos'è luna?

Luna è un runtime e una toolchain Lua 5.1 in un solo eseguibile statico. `luna run` esegue uno script Lua. `luna build` trasforma un programma in un binario statico che gira da solo, senza nient'altro installato.

## Devo installare prima Lua?

No. L'eseguibile `luna` contiene Lua 5.1.5, le sue librerie standard e i moduli di @std. `luna build` mette lo stesso runtime in ogni binario che crea.

## Ho bisogno di un compilatore C?

No. Luna contiene Clang, LLVM e LLD. Non esegue mai uno strumento del tuo sistema. `luna cc` e `luna c++` sono compilatori completi integrati in `luna`.

## Posso scaricare una release?

Non ancora. Luna non ha release già compilate. Compilalo dai sorgenti con xmake e Docker, come descrive il README del repository.

## Per quali sistemi può compilare luna?

Luna compila binari Linux che usano la libreria C musl, per `linux/amd64`, `linux/arm64` e `linux/rv64`. Windows, macOS e WebAssembly sono previsti, non disponibili. Vedi [Target e modalità di ottimizzazione](../reference/targets.md).

## Quanto è grande un binario?

Un programma che chiama `print` pesa 271,672 byte con la modalità predefinita `-O speed`, circa 265 KiB. Questa versione di luna lo ha misurato su `linux/amd64`. Con `-O size` pesa circa 230 KiB. Vedi [Rendi un binario più piccolo](../guides/size.md).

## Luna è stabile?

No. Luna è in fase pre-alpha. Comandi, flag e output possono cambiare da una versione all'altra. Le funzionalità che il README indica come completate funzionano e hanno test.

## Luna esegue il mio codice Lua 5.1?

Sì. Luna esegue Lua 5.1.5, quindi il codice scritto per Lua 5.1 gira in `luna run` e nei binari. Lua 5.1 non ha operatori sui bit né interi a 64 bit. [`@std.bit`] e [`@std.int64`] li forniscono.

## Luna ha un gestore di pacchetti?

No. `luna add` e `luna tidy` non sono ancora implementati. I moduli di un progetto sono file Lua nel progetto. La libreria standard, @std, è integrata.

## Dove mette luna la sua cache?

Luna usa `LUNA_CACHE_DIR` quando è impostata. Altrimenti usa `$XDG_CACHE_HOME/luna`, e poi `$HOME/.cache/luna`. Vedi [Variabili d'ambiente](../reference/environment.md).

## Dove trovo il significato di un messaggio?

Esegui `luna --explain` con il codice del messaggio, come `luna --explain E0299`. Vedi [Codici di errore e di lint](../reference/codes.md).
