---
title: Archivos y sistema
order: 10
---

# Archivos y sistema

Estos módulos trabajan con las rutas, los archivos, el entorno y los procesos de la máquina. Son los que un programa necesita primero: la mayoría de las herramientas de línea de comandos usan todos ellos.

| Módulo | Para qué sirve |
|---|---|
| [`@std.path`] | Une, divide y limpia rutas como texto. No lee el disco. |
| [`@std.fs`] | Lee, escribe, lista, copia y observa archivos y directorios. |
| [`@std.env`] | Lee y define variables de entorno, y encuentra los directorios de inicio, caché, configuración y temporales. |
| [`@std.process`] | Ejecuta otros programas, lee su salida y se comunica con ellos mientras se ejecutan. |
| [`@std.time`] | La hora actual, el reloj monótono, duraciones y pausas. |
| [`@std.signal`] | Maneja las señales que envía el sistema, como `INT` al pulsar Ctrl-C. |
| [`@std.tty`] | Terminales: colores, cursor, tamaño de la pantalla y las teclas que pulsa una persona. |

Cada función que puede fallar devuelve `nil`, un mensaje y un código. [`fs.exists`] sigue los enlaces, así que es falsa para un enlace roto.

## Ver también

- [Lee, escribe y observa archivos](../guides/files.md): archivos en la práctica.
- [Ejecuta otros programas](../guides/processes.md): procesos en la práctica.
- [Reinicia en cada guardado](../guides/watch.md): el vigilante de `luna run --watch`.
