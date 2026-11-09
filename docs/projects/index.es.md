---
title: Construye un programa real
order: 30
---

# Construye un programa real

Cada proyecto de esta sección es un programa completo. Cada uno combina varios módulos estándar, prueba su código y compila un binario.

1. [Un comando de tareas pendientes](todo.md) guarda una lista en un archivo. Usa [`@std.cli`], [`@std.fs`] y [`@std.json`], y tiene una prueba para el almacenamiento.
2. [Un acortador de enlaces](shortener.md) es un servidor web con una base de datos. Usa [`@std.http`] y [`@std.sql`]. Sus pruebas funcionan sin red, y se compila para un servidor arm64.
3. [Un resumen de registros](digest.md) es un script que lee un registro de accesos web y escribe un informe. Usa [`@std.regex`], [`@std.datetime`], [`@std.csv`] y [`@std.template`], y no necesita un proyecto.

Termina antes [Tu primer proyecto](../start/project.md). Los proyectos usan `luna init`, `luna run`, `luna test` y `luna build` sin explicarlos.
