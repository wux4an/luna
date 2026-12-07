---
title: Instal·la luna
order: 10
---

# Instal·la luna

Quan acabis tindràs un executable `luna`, i `luna --version` n'imprimeix la versió. La primera versió publicada és **Alba** (0.1.0). Luna s'executa a Linux (amd64, arm64 i riscv64); compila programes per a més sistemes, com diu [Targets](#targets).

Pots descarregar una versió publicada o compilar luna des del codi font.

## Descarrega una versió publicada

1. Descarrega el tarball de la teva arquitectura i el fitxer amb les sumes de comprovació. Fes servir `linux-arm64` o `linux-rv64` en lloc de `linux-amd64` en aquestes màquines.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Comprova el tarball amb les sumes de comprovació. L'ordre imprimeix `OK` per a ell.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Descomprimeix-lo i posa el directori al teu `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Comprova la versió.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

El directori conté `luna` i el seu `lib/`. Luna troba els seus fitxers en un directori `lib/luna/`, al costat de l'executable i en els tres directoris que hi ha per sobre, així que mantén `lib/` al costat de `luna` i no moguis l'executable sol. Un enllaç simbòlic a `luna` funciona, perquè luna troba el directori del programa que realment executa:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna és un programa estàtic. No necessita res més a la teva màquina i no fa servir cap compilador del teu sistema.

## Compila des del codi font

Necessites un programa: **xmake**, l'eina de compilació. Instal·la'l des de [xmake.io](https://xmake.io).

1. Clona el repositori i entra-hi.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compila luna.

   ```sh
   xmake
   ```

   La primera compilació triga molt. Descarrega la llavor, que és la versió Alba, i la comprova amb la suma fixada a `scripts/seed.lock`. Després la llavor compila el backend de luna, que és LLVM, Clang i LLD, a partir dels paquets d'Alpine i del codi font de LLVM, i compila luna amb ell. Les compilacions següents reutilitzen aquesta feina.

3. Comprova la versió.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

`xmake` escriu l'executable a `./luna`, a l'arrel del repositori. L'executable pesa uns 257 MiB, perquè el compilador hi va dins.

Docker no fa falta. És una manera més de compilar luna, des de zero i sense cap luna anterior: `xmake f --gen0=docker`. Així comprova el projecte que la llavor és honesta.

## Targets

`luna build` crea executables estàtics per a aquests targets amb el mateix `luna`, des de qualsevol d'ells:

- Linux: `linux/amd64`, `linux/arm64` i `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` i `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Els bundles amb la biblioteca C, les seves capçaleres i les biblioteques de runtime de cada target vénen amb la versió publicada i amb una compilació des del codi font. No instal·les res per a un target.

## Executa les proves (opcional)

`xmake smoke` executa totes les proves. Les proves s'executen amb un entorn buit, així que demostren que luna no necessita res del teu sistema. L'execució triga una estona.

Següent: [El teu primer programa](hello.md).
