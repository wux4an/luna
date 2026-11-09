---
title: Preguntas
order: 10
---

# Preguntas

## ¿Qué es luna?

Luna es un runtime y una cadena de herramientas de Lua 5.1 en un solo ejecutable estático. `luna run` ejecuta un script de Lua. `luna build` convierte un programa en un binario estático que se ejecuta por sí solo, sin tener nada más instalado.

## ¿Necesito instalar Lua primero?

No. El ejecutable `luna` contiene Lua 5.1.5, sus bibliotecas estándar y los módulos de @std. `luna build` incluye el mismo runtime en cada binario que genera.

## ¿Necesito un compilador de C?

No. Luna contiene Clang, LLVM y LLD. Nunca ejecuta una herramienta de tu sistema. `luna cc` y `luna c++` son compiladores completos integrados en `luna`.

## ¿Puedo descargar una versión publicada?

Todavía no. Luna no tiene versiones precompiladas. Compílalo desde el código fuente con xmake y Docker, como describe el README del repositorio.

## ¿Para qué sistemas puede compilar luna?

Luna compila binarios de Linux que usan la biblioteca C musl, para `linux/amd64`, `linux/arm64` y `linux/rv64`. Windows, macOS y WebAssembly están planificados, no disponibles. Consulta [Targets y modos de optimización](../reference/targets.md).

## ¿Qué tamaño tiene un binario?

Un programa que llama a `print` ocupa 271,672 bytes con el valor por defecto `-O speed`, unos 265 KiB. Esta versión de luna lo midió en `linux/amd64`. Con `-O size` ocupa unos 230 KiB. Consulta [Haz un binario más pequeño](../guides/size.md).

## ¿Es luna estable?

No. Luna está en pre-alpha. Los comandos, las banderas y la salida pueden cambiar de una versión a otra. Las funciones que el README marca como terminadas funcionan y tienen pruebas.

## ¿Luna ejecuta mi código de Lua 5.1?

Sí. Luna ejecuta Lua 5.1.5, así que el código escrito para Lua 5.1 se ejecuta en `luna run` y en los binarios. Lua 5.1 no tiene operadores de bits ni enteros de 64 bits. [`@std.bit`] y [`@std.int64`] los proporcionan.

## ¿Luna tiene un gestor de paquetes?

No. `luna add` y `luna tidy` todavía no están implementados. Los módulos propios de un proyecto son archivos de Lua dentro del proyecto. La biblioteca estándar, @std, viene integrada.

## ¿Dónde guarda luna su caché?

Luna usa `LUNA_CACHE_DIR` cuando está definida. Si no, usa `$XDG_CACHE_HOME/luna`, y después `$HOME/.cache/luna`. Consulta [Variables de entorno](../reference/environment.md).

## ¿Dónde encuentro el significado de un mensaje?

Ejecuta `luna --explain` con el código del mensaje, como `luna --explain E0299`. Consulta [Códigos de error y de lint](../reference/codes.md).
