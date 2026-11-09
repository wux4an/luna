---
title: Instala luna
order: 10
---

# Instala luna

Al terminar tendrás un ejecutable `luna`, y `luna --version` imprime su versión. Luna aún no tiene una versión publicada, así que la compilas desde el código fuente en Linux x86_64.

Necesitas dos programas en tu equipo:

- **xmake**, la herramienta de compilación. Instálala desde [xmake.io](https://xmake.io).
- **Docker**. La compilación ejecuta un contenedor de Alpine Linux que compila el compilador de luna.

No necesitas nada más. La compilación no usa ningún compilador de tu sistema.

1. Clona el repositorio y entra en él.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compila luna.

   ```sh
   xmake
   ```

   La primera compilación tarda mucho, porque compila LLVM y Clang dentro del contenedor. Las siguientes reutilizan ese trabajo.

3. Comprueba la versión.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 (backend API 1)
   ```

## Dónde queda el ejecutable

`xmake` escribe el ejecutable en `./luna`, en la raíz del repositorio. El ejecutable pesa unos 257 MiB, porque el compilador va dentro.

Luna busca sus archivos en un directorio `lib/luna/`. Lo busca junto al ejecutable y en los tres directorios que están encima de él. Mantén `lib/` junto a `luna`, y no muevas el ejecutable solo.

Para ejecutar `luna` desde cualquier lugar, enlázalo en un directorio de tu `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

Un enlace simbólico funciona, porque luna encuentra el directorio del programa que realmente ejecuta.

## Targets

La compilación por defecto incluye solo el paquete para Linux x86_64. Para compilar programas para otro target de Linux, compila también su paquete:

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Cada paquete contiene la biblioteca C, sus cabeceras y las bibliotecas de ejecución de un target. Necesitas el paquete antes de compilar para su target.

## Ejecuta las pruebas (opcional)

`xmake smoke` ejecuta todas las pruebas. Las pruebas se ejecutan con un entorno vacío, así que demuestran que luna no necesita nada de tu sistema. La ejecución tarda un rato.

Siguiente: [Tu primer programa](hello.md).
