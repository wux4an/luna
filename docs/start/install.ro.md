---
title: Instalează luna
order: 10
---

# Instalează luna

La final vei avea un executabil `luna`, iar `luna --version` îi afișează versiunea. Prima versiune publicată este **Alba** (0.1.0). Luna rulează pe Linux (amd64, arm64 și riscv64); compilează programe pentru mai multe sisteme, după cum spune [Targets](#targets).

Poți descărca o versiune publicată sau poți compila luna din codul sursă.

## Descarcă o versiune publicată

1. Descarcă arhiva tarball pentru arhitectura ta și fișierul cu sumele de control. Folosește `linux-arm64` sau `linux-rv64` în loc de `linux-amd64` pe acele mașini.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Verifică arhiva cu sumele de control. Comanda afișează `OK` pentru ea.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Dezarhivează-o și pune directorul în `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Verifică versiunea.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

Directorul conține `luna` și `lib/` al său. Luna își găsește fișierele într-un director `lib/luna/`, lângă executabil și în cele trei directoare de deasupra lui, așa că păstrează `lib/` lângă `luna` și nu muta executabilul singur. O legătură simbolică la `luna` funcționează, pentru că luna găsește directorul programului pe care îl rulează de fapt:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna este un program static. Nu are nevoie de nimic altceva pe mașina ta și nu folosește niciun compilator din sistemul tău.

## Compilează din codul sursă

Ai nevoie de un singur program: **xmake**, instrumentul de compilare. Instalează-l de pe [xmake.io](https://xmake.io).

1. Clonează depozitul și intră în el.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compilează luna.

   ```sh
   xmake
   ```

   Prima compilare durează mult. Descarcă sămânța, adică versiunea Alba, și o verifică cu suma fixată în `scripts/seed.lock`. Apoi sămânța compilează backend-ul lunei, adică LLVM, Clang și LLD, din pachetele Alpine și din codul sursă al LLVM, și compilează luna cu el. Compilările următoare reutilizează acea muncă.

3. Verifică versiunea.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

`xmake` scrie executabilul în `./luna`, în rădăcina depozitului. Executabilul are circa 257 MiB, pentru că are compilatorul în interior.

Docker nu este necesar. Este încă un mod de a compila luna, de la zero și fără o luna anterioară: `xmake f --gen0=docker`. Așa verifică proiectul că sămânța este cinstită.

## Targets

`luna build` creează executabile statice pentru aceste ținte cu aceeași `luna`, din oricare dintre ele:

- Linux: `linux/amd64`, `linux/arm64` și `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` și `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Bundle-urile cu biblioteca C, antetele ei și bibliotecile de runtime ale fiecărei ținte vin cu versiunea publicată și cu o compilare din codul sursă. Nu instalezi nimic pentru o țintă.

## Rulează testele (opțional)

`xmake smoke` rulează toate testele. Testele rulează cu un mediu gol, deci arată că luna nu are nevoie de nimic din sistemul tău. Rularea durează o vreme.

Următorul: [Primul tău program](hello.md).
