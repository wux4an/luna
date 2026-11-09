---
title: Crear programas
order: 110
---

# Crear programas

Estos módulos te ayudan a crear programas completos: sus líneas de comandos, su salida, sus traducciones, sus pruebas, sus benchmarks y sus archivos.

| Módulo | Para qué sirve |
|---|---|
| [`@std.cli`] | Programas de línea de comandos con opciones, comandos, ayuda y preguntas. |
| [`@std.log`] | Registros con niveles y campos, como texto o JSON. |
| [`@std.color`] | Colores y estilos para la salida de la terminal. |
| [`@std.tty`] | Terminales: el cursor, el tamaño de la pantalla y las teclas que pulsa una persona. |
| [`@std.i18n`] | Mensajes traducidos, con las formas plurales de cada idioma. |
| [`@std.test`] | Pruebas con grupos, casos, snapshots, espías y tiempo falso. |
| [`@std.bench`] | Benchmarks que informan el tiempo y la tasa de cada función. |
| [`@std.embed`] | Archivos que `luna build` incluye dentro de un binario. |
| [`@std.cc`] | Ejecuta los compiladores de C y C++ de luna desde un script bajo `luna run`. |

## Ver también

- [Escribe una aplicación de línea de comandos](../guides/commands.md): `@std.cli` en la práctica.
- [Organiza y filtra las pruebas](../guides/tests.md): `@std.test` en la práctica.
- [Traduce un programa](../guides/translate.md): `@std.i18n` en la práctica.
