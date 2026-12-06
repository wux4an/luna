---
title: Instal·lar luna
order: 10
---

# Instal·lar luna

Quan acabeu, teniu un executable `luna` i `luna --version` imprimeix la seva versió. Luna encara no té cap versió publicada, així que la compileu des del codi font a Linux x86_64.

Necessiteu dos programes a la vostra màquina:

- **xmake**, l'eina de compilació. Instal·leu-la des de [xmake.io](https://xmake.io).
- **Docker**. La compilació executa un contenidor d'Alpine Linux que compila el compilador de luna.

No cal res més. La compilació no fa servir cap compilador del vostre sistema.

1. Cloneu el repositori i entreu-hi.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compileu luna.

   ```sh
   xmake
   ```

   La primera compilació triga molt, perquè compila LLVM i Clang dins del contenidor. Les compilacions següents reaprofiten aquest treball.

3. Comproveu la versió.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

## On va l'executable

`xmake` escriu l'executable a `./luna`, a l'arrel del repositori. L'executable ocupa uns 257 MiB, perquè el compilador hi és dins.

Luna troba els seus fitxers en un directori `lib/luna/`. El busca al costat de l'executable i als tres directoris superiors. Manteniu `lib/` al costat de `luna`, i no mogueu només l'executable.

Per executar `luna` des de qualsevol lloc, enllaceu-lo en un directori del vostre `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

Un enllaç simbòlic funciona, perquè luna troba el directori del programa que realment executa.

## Objectius

La compilació per defecte inclou només el bundle per a x86_64 Linux. Per compilar programes per a un altre objectiu de Linux, compila'n també el bundle:

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Cada bundle conté la biblioteca C, les seves capçaleres i les biblioteques d'execució per a un objectiu. Necessites el bundle abans de compilar per al seu objectiu.

## Executar les proves (opcional)

`xmake smoke` executa totes les proves. Les proves s'executen amb un entorn buit, així que demostren que luna no necessita res del vostre sistema. L'execució triga una estona.

Següent: [El primer programa](hello.md).
