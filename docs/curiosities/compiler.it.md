---
title: Un compilatore C dentro
order: 30
---

# Un compilatore C dentro

`luna cc` è un compilatore C completo, e `luna c++` è un compilatore C++ completo. Entrambi sono Clang. Il linker è LLD. Entrambi sono dentro l'eseguibile `luna`, quindi girano con un ambiente vuoto e non hanno bisogno di `PATH`:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

Le versioni sono quelle con cui luna è stato compilato:

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

La riga di Clang dice `Alpine` perché il compilatore è costruito dai sorgenti LLVM di Alpine Linux. Luna fissa la versione esatta in `scripts/alpine.lock`.

## Come girano le parti

Il driver di Clang lavora in due passi. Trasforma i tuoi flag in una lista di job, e poi esegue ciascun job. Luna tiene entrambi i passi dentro di sé:

- **I job di compilazione** eseguono di nuovo luna, con un flag che gli dice di compilare un file. Un crash di compilazione ferma solo quel job, e ogni job parte con uno stato globale pulito, come farebbe un Clang separato.
- **Il job di linking** esegue LLD, anch'esso dentro luna.

Il compilatore non esegue mai nessun programma tranne se stesso. È la regola che rende possibile [un solo binario](../concepts/binary.md): non viene chiamato nulla sulla tua macchina.

## I valori predefiniti stanno in un file

I valori predefiniti di ogni target sono in un file di configurazione di Clang, `luna.cfg`, dentro il bundle del target. Il suo percorso compare nell'output di `luna cc --version`. Per `x86_64` imposta il sysroot, che contiene la libreria C e i suoi header. Seleziona compiler-rt e libunwind come librerie di runtime, libc++ come libreria C++, LLD come linker e il collegamento statico. Puoi leggere il file per vedere esattamente che cosa usa una compilazione.

## Gli altri strumenti

Luna contiene anche gli strumenti LLVM che accompagnano un compilatore, con gli stessi argomenti dei programmi originali:

- `ar` crea le librerie statiche, e `ranlib` ne indicizza il contenuto.
- `nm` elenca i simboli di un file oggetto.
- `objcopy` e `strip` modificano i file oggetto.
- `readelf` mostra la struttura di un file ELF, per esempio `luna readelf -h dist/hello`.

## Che cosa non può fare un binario statico

Un binario statico non ha un caricatore dinamico, quindi alcuni sanitizer non possono girarci. Luna li rifiuta quando li chiedi:

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

Il sanitizer per il comportamento indefinito, `-fsanitize=undefined`, funziona, e così le opzioni di copertura e di profilazione.

Vedi anche: [Auto-compilazione](selfhosting.md), dove il compilatore compila se stesso.
