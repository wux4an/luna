---
title: Instala luna
order: 10
---

# Instala luna

Al terminar tendrás un ejecutable `luna`, y `luna --version` imprime su versión. La primera versión publicada es **Alba** (0.1.0). Luna se ejecuta en Linux (amd64, arm64 y riscv64); compila programas para más sistemas, como dice [Targets](#targets).

Puedes descargar una versión publicada o compilar luna desde el código fuente.

## Descarga una versión publicada

1. Descarga el tarball de tu arquitectura y el archivo con las sumas de comprobación. Usa `linux-arm64` o `linux-rv64` en lugar de `linux-amd64` en esas máquinas.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Comprueba el tarball con las sumas de comprobación. El comando imprime `OK` para él.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Descomprímelo y pon el directorio en tu `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Comprueba la versión.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

El directorio contiene `luna` y su `lib/`. Luna busca sus archivos en un directorio `lib/luna/`, junto al ejecutable y en los tres directorios que están encima de él, así que mantén `lib/` junto a `luna` y no muevas el ejecutable solo. Un enlace simbólico a `luna` funciona, porque luna encuentra el directorio del programa que realmente ejecuta:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna es un programa estático. No necesita nada más en tu equipo y no usa ningún compilador de tu sistema.

## Compila desde el código fuente

Necesitas un programa: **xmake**, la herramienta de compilación. Instálala desde [xmake.io](https://xmake.io).

1. Clona el repositorio y entra en él.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compila luna.

   ```sh
   xmake
   ```

   La primera compilación tarda mucho. Descarga la semilla, que es la versión Alba, y la comprueba con la suma fijada en `scripts/seed.lock`. Después la semilla compila el backend de luna, que es LLVM, Clang y LLD, a partir de los paquetes de Alpine y del código fuente de LLVM, y compila luna con él. Las siguientes compilaciones reutilizan ese trabajo.

3. Comprueba la versión.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

`xmake` escribe el ejecutable en `./luna`, en la raíz del repositorio. El ejecutable pesa unos 257 MiB, porque el compilador va dentro.

Docker no hace falta. Es una forma más de compilar luna, desde cero y sin ningún luna anterior: `xmake f --gen0=docker`. Así comprueba el proyecto que la semilla es honesta.

## Targets

`luna build` crea ejecutables estáticos para estos targets con el mismo `luna`, desde cualquiera de ellos:

- Linux: `linux/amd64`, `linux/arm64` y `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` y `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Los bundles con la biblioteca C, sus cabeceras y las bibliotecas de runtime de cada target vienen con la versión publicada y con una compilación desde el código fuente. No instalas nada para un target.

## Ejecuta las pruebas (opcional)

`xmake smoke` ejecuta todas las pruebas. Las pruebas se ejecutan con un entorno vacío, así que demuestran que luna no necesita nada de tu sistema. La ejecución tarda un rato.

Siguiente: [Tu primer programa](hello.md).
