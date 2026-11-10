---
title: Glossario
order: 40
---

# Glossario

Le parole che luna usa, con il loro significato nella documentazione di luna.

| Termine | Significato |
|---|---|
| binario | Un eseguibile che fa `luna build`. Esegue un programma, con il runtime Lua al suo interno. |
| bytecode | La forma compilata di un file Lua, che luna esegue e conserva in ogni binario. |
| cache | La directory dove `luna build` conserva il runtime compilato e i moduli di @std. Vedi [Variabili d'ambiente](../reference/environment.md). |
| chunk | Un pezzo di codice Lua caricato ed eseguito come unità. |
| codice | L'identificatore che luna stampa con ogni messaggio, come `E0299` o `L1002`. Vedi [Codici di errore e di lint](../reference/codes.md). |
| doctest | Un esempio in un commento di documentazione o in una guida, che luna esegue come test. |
| punto di ingresso | Lo script che `luna run` avvia, o che `luna build` trasforma in un binario. |
| convenzione degli errori | Il modo in cui una funzione di `@std` segnala un fallimento: restituisce `nil`, un messaggio e un codice. |
| guida | Una pagina del sito di documentazione, scritta in Markdown nella directory `docs/`. |
| elemento | Una funzione, un valore, un tipo o un metodo documentato da `luna doc`. |
| livello | Quanto è rigoroso un lint: `allow` tace, `warn` è un avviso e `deny` è un errore. |
| lint | Un controllo che `luna lint` esegue sul codice Lua. |
| LuaLS | Il server di linguaggio Lua che luna esegue per il lint, la formattazione, la documentazione e il supporto agli editor. Viene installato con luna. |
| modulo | Un file Lua che `require` carica, oppure un modulo standard di `@std`. |
| modulo misto | Un modulo di @std con un'API Lua sopra un nucleo nativo. Il nucleo fa il lavoro che Lua non sa fare bene. |
| progetto | Una directory con un file `Luna.toml`. |
| radice | La directory di un progetto: la directory più vicina che contiene `Luna.toml`. I nomi dei moduli sono relativi a essa. |
| script | Un file Lua che `luna run` esegue. |
| binario statico | Un eseguibile che non ha bisogno di una libreria condivisa sulla macchina dove gira. Luna li compila con la libreria C musl. |
| target | Il sistema operativo e la CPU per cui è compilato un binario, come `linux/arm64`. Vedi [Target e modalità di ottimizzazione](../reference/targets.md). |
| task | Un'unità di lavoro che [`@std.async`] esegue mentre gli altri task attendono. |
| tripla | Un target scritto come `cpu-vendor-os-environment`, come `aarch64-unknown-linux-musl`. |
