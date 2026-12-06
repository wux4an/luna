---
title: Installa luna
order: 10
---

# Installa luna

Alla fine avrai un eseguibile `luna` e `luna --version` stamperà la sua versione. Luna non ha ancora una release, quindi la compili dai sorgenti su Linux x86_64.

Ti servono due programmi sulla tua macchina:

- **xmake**, lo strumento di compilazione. Installalo da [xmake.io](https://xmake.io).
- **Docker**. La compilazione esegue un container Alpine Linux che compila il compilatore di luna.

Non serve altro. La compilazione non usa un compilatore del tuo sistema.

1. Clona il repository ed entra nella directory.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compila luna.

   ```sh
   xmake
   ```

   La prima compilazione richiede molto tempo, perché compila LLVM e Clang dentro il container. Le compilazioni successive riutilizzano quel lavoro.

3. Controlla la versione.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

## Dove finisce l'eseguibile

`xmake` scrive l'eseguibile in `./luna`, nella radice del repository. L'eseguibile occupa circa 257 MiB, perché il compilatore è dentro di esso.

Luna trova i propri file in una directory `lib/luna/`. La cerca accanto all'eseguibile e nelle tre directory sopra di essa. Tieni `lib/` accanto a `luna`, e non spostare da solo l'eseguibile.

Per eseguire `luna` da qualsiasi posto, collegalo a una directory nel tuo `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

Un link simbolico funziona, perché luna trova la directory del programma che esegue davvero.

## Target

La compilazione di default include il bundle solo per Linux x86_64. Per compilare programmi per un altro target Linux, compila anche il suo bundle:

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Ogni bundle contiene la libreria C, le sue intestazioni e le librerie di runtime per un solo target. Ti serve il bundle prima di compilare per il suo target.

## Esegui i test (facoltativo)

`xmake smoke` esegue tutti i test. I test girano con un ambiente vuoto, quindi dimostrano che luna non usa nulla del tuo sistema. L'esecuzione richiede un po' di tempo.

Avanti: [Il tuo primo programma](hello.md).
