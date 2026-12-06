---
title: Configurar un proyecto
order: 70
---

# Configurar un proyecto

Un proyecto guarda sus ajustes en `Luna.toml`, en su raíz. Luna lee el archivo en cada comando del proyecto. Esta guía muestra cómo definir la entrada, la salida y los targets, y dónde se describen los demás ajustes.

## Definir la entrada y la salida

`[build]` define el programa que usan `luna build` y `luna run`. La `entry` es el script, y la `output` es el directorio de los binarios:

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

Con este archivo, `luna run` ejecuta `src/app.lua`, y `luna build` escribe `out/greeter`. Las rutas son relativas al proyecto, y no pueden salir de él.

## Compilar para varios targets

`targets` lista los targets para los que `luna build` compila. Cada target produce un binario, con el nombre del paquete, el sistema operativo y la CPU:

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Ejecutar `luna build` en este proyecto escribe dos binarios en `dist`:

```text
☾ luna build  greeter 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built greeter 0.1.0 in 0.8 s
  dist/greeter-linux-amd64   266 KB
  dist/greeter-linux-arm64   270 KB
```

Las opciones de `luna build` reemplazan estos ajustes. Por ejemplo, `luna build -t linux/rv64` compila para un solo target. Ver [Compilar para otra CPU](cross.md).

## Elegir la optimización

`optimize` acepta `speed` (el valor por defecto), `size` o `debug`:

```toml
[build]
optimize = "size"
```

Ver [Hacer un binario más pequeño](size.md) para el efecto de cada valor.

## Definir las pruebas

`[test]` define dónde busca `luna test` los archivos, cuánto puede tardar cada archivo y cuántos se ejecutan a la vez:

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

Ver [Organizar y filtrar pruebas](tests.md).

## Definir el lint, el formato y la documentación

`[lint]` define los niveles de los lints. `[fmt]` define el estilo de `luna fmt`. `[doc]` define el sitio que construye `luna doc`. Cada uno tiene su propia guía: [Configurar el linter](lint.md), [Dar formato al código](format.md) y [Documentar tu código](document.md).

## Revisar el archivo

Luna rechaza un archivo con una clave desconocida o un valor incorrecto antes de ejecutar cualquier comando. El mensaje nombra la clave y su código. Por ejemplo, una clave mal escrita da `E0602`. Ver [Solución de problemas](../help/troubleshooting.md) y [Luna.toml](../reference/toml.md) para cada tabla y clave.

## Ver también

- [Luna.toml](../reference/toml.md): cada tabla y clave, con su tipo y su valor por defecto.
- [El comando luna](../reference/cli.md): las opciones que reemplazan estos ajustes.
