---
title: Un solo binario
order: 10
---

# Un solo binario

Luna è un solo eseguibile. Contiene la macchina virtuale Lua 5.1, la libreria standard, la riga di comando e un compilatore C e C++ completo. Il compilatore è Clang, con LLVM per la generazione del codice e LLD per il linking. Il file occupa circa 257 MiB, e la maggior parte è il compilatore.

Luna è costruito su due livelli. Il livello anteriore è in C e Lua: la VM, i moduli di `@std` e i comandi. Il livello posteriore è in C++: il compilatore, costruito una volta sola da sorgenti fissati. I due livelli comunicano attraverso una piccola interfaccia C che passa semplici liste di argomenti. Nessun tipo C++ attraversa quell'interfaccia.

## Perché nessuno strumento dall'host

Luna non chiama mai un programma installato sulla tua macchina. Non ha bisogno di `cc`, `ld`, `ar` né di un `PATH`. Puoi verificarlo eseguendo il compilatore con un ambiente vuoto:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

Il compilatore dentro luna pianifica il lavoro come fa Clang. Ogni passo di compilazione esegue di nuovo luna, in una modalità che compila un solo file. Il passo di linking esegue LLD, che è anch'esso dentro luna. Il compilatore non esegue mai nessun altro programma.

L'alternativa è il disegno usuale, in cui un driver del compilatore chiama `cc`, `ld` e `ar` del sistema. Quel disegno dà un eseguibile piccolo e usa gli strumenti che hai già. Però significa che l'output dipende da ciò che è installato, e ogni macchina deve avere le versioni giuste prima che qualcosa venga compilato. Luna ha scelto l'altra strada. Gli stessi sorgenti danno gli stessi byte, qualunque sia il percorso del progetto o la directory da cui compili.

## Il costo

L'eseguibile è grande. Lo compili una volta sola, dai sorgenti, con xmake e Docker. Dopo, per girare non ha bisogno di nient'altro: tienilo insieme alla sua directory `lib/` e funziona. La prima compilazione di un programma per un target può richiedere minuti, perché luna compila per quel target ogni modulo standard che il programma usa. Le compilazioni successive riusano la cache.

## Le parti del binario

- **La VM e i comandi.** Il comando `luna` è un programma Lua costruito su `@std.cli`, quindi il suo aiuto e i suoi errori corrispondono a quelli della libreria standard.
- **Il compilatore.** `luna cc` e `luna c++` accettano i flag di Clang. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` e `readelf` sono gli strumenti LLVM con gli stessi argomenti.
- **I dati.** I bundle dei target, con la libreria C e le intestazioni per ogni target, sono file accanto all'eseguibile in `lib/luna/`. Luna li trova a partire dalla propria posizione, quindi funziona anche un collegamento simbolico a `luna`.

Vedi anche: [Esecuzione e compilazione](runtime.md) per come il tuo programma diventa un binario, e [Un compilatore C dentro](../curiosities/compiler.md) per il compilatore.
