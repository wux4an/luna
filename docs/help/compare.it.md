---
title: luna e altri strumenti
order: 30
---

# luna e altri strumenti

Questa pagina confronta luna con gli strumenti che le persone considerano più spesso per lo stesso lavoro. Ogni sezione dice che cosa fa bene l'altro strumento, quando luna è la scelta migliore e quando non lo è.

## Lua standard e LuaRocks

Lua 5.1 standard è un piccolo interprete. LuaRocks installa le librerie che altri hanno pubblicato. Luna esegue Lua 5.1.5, quindi il codice scritto per Lua standard gira in `luna run`. Luna aggiunge i moduli standard di `@std` per file, reti, database, testo e altro. Inoltre compila dei binari, e include un linter, un formattatore e uno strumento di documentazione.

Scegli luna quando vuoi un solo eseguibile che fa tutto questo, e un binario come risultato. Scegli Lua standard con LuaRocks quando ti serve una libreria che esiste solo in LuaRocks. Luna non ha ancora un gestore di pacchetti: `luna add` non è implementato.

## LuaJIT

LuaJIT implementa Lua 5.1 con un compilatore just-in-time e un'interfaccia di funzioni esterne (FFI) per chiamare librerie C. Luna non ha JIT. Esegue l'interprete standard di Lua 5.1, e non ha FFI.

Scegli LuaJIT quando un programma passa il suo tempo in cicli numerici stretti, o quando chiama librerie C tramite l'FFI. Scegli luna quando vuoi un solo binario statico con la libreria standard, un compilatore e gli altri strumenti di questo sito.

## Deno e Bun

Deno e Bun eseguono JavaScript e TypeScript. Ciascuno ha una grande libreria standard e un ecosistema di pacchetti, e ciascuno può creare un solo eseguibile da un programma.

Scegli Deno o Bun quando il tuo team scrive JavaScript o TypeScript, o quando ti servono pacchetti da npm. Scegli luna quando il tuo codice è Lua, o quando vuoi un binario statico che non ha bisogno di un compilatore sull'host.

## Go

Go compila in binari statici. Ha tipi statici, una grande libreria standard e la concorrenza integrata nel linguaggio.

Scegli Go quando un programma ha bisogno di tipi statici, o quando vuoi un ecosistema maturo e un team che già conosce Go. Scegli luna quando il codice è Lua, quando utenti o operatori devono cambiare gli script senza ricompilare, o quando il tuo team conosce Lua.

## Quando non usare luna

Usa un altro strumento quando si verifica una di queste condizioni:

- Ti serve un binario per Windows, macOS o WebAssembly. Luna non li compila ancora.
- Ti serve una release stabile. Luna è in fase pre-alpha, e i suoi comandi e il suo output possono cambiare.
- Ti serve una libreria che esiste solo in LuaRocks o solo con LuaJIT.

## Vedi anche

- [Domande](faq.md): risposte brevi su che cos'è luna e che cosa non è.
- [Target e modalità di ottimizzazione](../reference/targets.md): i target che luna compila oggi.
