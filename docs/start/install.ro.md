---
title: Instalează luna
order: 10
---

# Instalează luna

Până la final ai un executabil `luna`, iar `luna --version` afișează versiunea lui. Luna nu are încă o versiune lansată, așa că o compilezi din sursă pe x86_64 Linux.

Ai nevoie de două programe pe mașina ta:

- **xmake**, unealta de compilare. Instaleaz-o de la [xmake.io](https://xmake.io).
- **Docker**. Compilarea rulează un container Alpine Linux care compilează compilatorul luna.

Nu ai nevoie de nimic altceva. Compilarea nu folosește un compilator din sistemul tău.

1. Clonează depozitul și intră în el.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compilează luna.

   ```sh
   xmake
   ```

   Prima compilare durează mult, pentru că compilează LLVM și Clang în container. Compilările următoare refolosesc acel lucru.

3. Verifică versiunea.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

## Unde ajunge executabilul

`xmake` scrie executabilul în `./luna`, în rădăcina depozitului. Executabilul are aproximativ 257 MiB, pentru că compilatorul este în interiorul lui.

Luna își găsește fișierele într-un director `lib/luna/`. Le caută lângă executabil și în cele trei directoare de deasupra lui. Ține `lib/` lângă `luna` și nu muta executabilul singur.

Ca să rulezi `luna` de oriunde, creează un link în un director din `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

Un link simbolic funcționează, pentru că luna găsește directorul programului pe care îl rulează de fapt.

## Ținte

Compilarea implicit include bundle-ul doar pentru x86_64 Linux. Ca să compilezi programe pentru o altă țintă Linux, compilează și bundle-ul ei:

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Fiecare bundle conține biblioteca C, anteturile ei și bibliotecile runtime pentru o țintă. Ai nevoie de bundle înainte să compilezi pentru ținta lui.

## Rulează testele (opțional)

`xmake smoke` rulează toate testele. Testele rulează cu un mediu gol, ca să arate că luna nu are nevoie de nimic din sistemul tău. Rularea durează ceva.

Urmează: [Primul tău program](hello.md).
