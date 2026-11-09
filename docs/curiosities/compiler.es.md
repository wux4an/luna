---
title: Un compilador de C dentro
order: 30
---

# Un compilador de C dentro

`luna cc` es un compilador de C completo, y `luna c++` es un compilador de C++ completo. Ambos son Clang. El enlazador es LLD. Los dos están dentro del ejecutable `luna`, así que funcionan con un entorno vacío y no necesitan `PATH`:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

Las versiones son las que se usaron para compilar luna:

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

La línea de Clang dice `Alpine` porque el compilador se construye a partir de las fuentes de LLVM de Alpine Linux. Luna fija la versión exacta en `scripts/alpine.lock`.

## Cómo funcionan las piezas

El controlador de Clang trabaja en dos pasos. Convierte tus banderas en una lista de trabajos, y ejecuta cada trabajo. Luna mantiene los dos pasos dentro de sí mismo:

- **Los trabajos de compilación** ejecutan luna de nuevo, con una bandera que le indica compilar un solo archivo. Un fallo de compilación detiene solo ese trabajo, y cada trabajo empieza con un estado global limpio, como lo haría un Clang separado.
- **El trabajo de enlazado** ejecuta LLD, que también está dentro de luna.

El compilador nunca ejecuta ningún programa salvo a sí mismo. Esa es la regla que hace posible [un solo binario](../concepts/binary.md): nada de tu máquina se llama.

## Los valores por defecto están en un archivo

Los valores por defecto de cada target están en un archivo de configuración de Clang, `luna.cfg`, dentro del paquete del target. Su ruta aparece en la salida de `luna cc --version`. Para `x86_64` define el sysroot, que contiene la biblioteca C y sus cabeceras. Selecciona compiler-rt y libunwind como bibliotecas de runtime, libc++ como biblioteca de C++, LLD como enlazador y el enlace estático. Puedes leer el archivo para ver exactamente qué usa una compilación.

## Las otras herramientas

Luna también contiene las herramientas de LLVM que acompañan a un compilador, con los mismos argumentos que sus programas originales:

- `ar` crea bibliotecas estáticas, y `ranlib` las indexa.
- `nm` lista los símbolos de un archivo objeto.
- `objcopy` y `strip` modifican archivos objeto.
- `readelf` muestra la estructura de un archivo ELF, como `luna readelf -h dist/hello`.

## Lo que un binario estático no puede hacer

Un binario estático no tiene cargador dinámico, así que algunos sanitizadores no pueden ejecutarse en él. Luna los rechaza cuando los pides:

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

El sanitizador de comportamiento indefinido, `-fsanitize=undefined`, funciona, y también la cobertura y las opciones de perfilado.

Consulta también: [Autocompilación](selfhosting.md), donde el compilador se construye a sí mismo.
