---
title: Installare luna
order: 10
---

# Installare luna

Alla fine hai un eseguibile `luna`, e `luna --version` stampa la sua versione. La prima versione pubblicata è **Alba** (0.1.0). Luna gira su Linux (amd64, arm64 e riscv64); compila programmi per altri sistemi, come dice [Targets](#targets).

Puoi scaricare una versione pubblicata, oppure compilare luna dal codice sorgente.

## Scaricare una versione pubblicata

1. Scarica il tarball della tua architettura e il file con le somme di controllo. Usa `linux-arm64` o `linux-rv64` al posto di `linux-amd64` su quelle macchine.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Verifica il tarball con le somme di controllo. Il comando stampa `OK` per esso.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Decomprimilo e metti la directory nel tuo `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Controlla la versione.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

La directory contiene `luna` e la sua `lib/`. Luna trova i suoi file in una directory `lib/luna/`, accanto all'eseguibile e nelle tre directory sopra di esso, quindi tieni `lib/` accanto a `luna` e non spostare l'eseguibile da solo. Un collegamento simbolico a `luna` funziona, perché luna trova la directory del programma che esegue davvero:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna è un programma statico. Non ha bisogno di nient'altro sulla tua macchina e non usa nessun compilatore del tuo sistema.

## Compilare dal codice sorgente

Ti serve un solo programma: **xmake**, lo strumento di compilazione. Installalo da [xmake.io](https://xmake.io).

1. Clona il repository ed entraci.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compila luna.

   ```sh
   xmake
   ```

   La prima compilazione richiede molto tempo. Scarica il seme, cioè la versione Alba, e lo verifica con la somma fissata in `scripts/seed.lock`. Poi il seme compila il backend di luna, cioè LLVM, Clang e LLD, dai pacchetti di Alpine e dal codice sorgente di LLVM, e compila luna con esso. Le compilazioni successive riutilizzano quel lavoro.

3. Controlla la versione.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

`xmake` scrive l'eseguibile in `./luna`, nella radice del repository. L'eseguibile pesa circa 257 MiB, perché il compilatore è al suo interno.

Docker non serve. È un altro modo di compilare luna, da zero e senza nessun luna precedente: `xmake f --gen0=docker`. È il modo in cui il progetto verifica che il seme sia onesto.

## Targets

`luna build` crea eseguibili statici per questi target con lo stesso `luna`, da uno qualsiasi di essi:

- Linux: `linux/amd64`, `linux/arm64` e `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` e `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

I bundle con la libreria C, i suoi header e le librerie di runtime di ogni target arrivano con la versione pubblicata e con una compilazione dal codice sorgente. Non installi nulla per un target.

## Esegui i test (facoltativo)

`xmake smoke` esegue tutti i test. I test girano con un ambiente vuoto, quindi dimostrano che luna non ha bisogno di nulla del tuo sistema. L'esecuzione richiede un po' di tempo.

Avanti: [Il tuo primo programma](hello.md).
