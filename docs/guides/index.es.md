---
title: Guías prácticas
order: 40
---

# Guías prácticas

Cada guía responde a una pregunta. Busca el objetivo que tienes y lee su guía. Los ejemplos que se ejecutan están probados, así que muestran lo que luna hace hoy.

## Herramientas

- [Reiniciar en cada guardado](watch.md): ejecuta de nuevo un script o las pruebas cuando cambia un archivo.
- [Organizar y filtrar pruebas](tests.md): nombra los archivos, agrupa las pruebas y ejecuta algunas.
- [Medir el rendimiento del código](bench.md): mide cuánto tarda una función.
- [Ver cómo encajan los módulos](graph.md): un árbol, una imagen o un mapa de tamaños de los módulos del programa, con `luna graph`.
- [Configurar el linter](lint.md): encuentra problemas, cambia sus niveles y corrígelos.
- [Dar formato al código](format.md): mantén el mismo diseño del código en todos los archivos.
- [Documentar tu código](document.md): escribe comentarios de documentación y genera el sitio.
- [Configurar un proyecto](config.md): define la entrada, la salida, los targets y las pruebas en `Luna.toml`.
- [Ejecutar las tareas de un proyecto](project-tasks.md): da nombre a los trabajos en `Luna.toml` y ejecútalos con `luna task`.
- [Usar bibliotecas de otros](dependencies.md): añade bibliotecas git con `luna add` y mantenlos fieles con `luna tidy`.
- [Usar luna dentro de LÖVE, Cuberite y otros motores](bridge.md): llega a `@std` desde el Lua de un motor, con `luna bridge`.

## Compilación

- [Compilar para otra CPU](cross.md): genera un binario para otro target.
- [Hacer un binario más pequeño](size.md): elige la optimización y mantén el binario pequeño.
- [Incluir archivos dentro del binario](embed.md): incrusta los archivos que lee el programa.
- [Compilar C con luna cc](native.md): compila programas en C con el compilador incluido en luna.
- [Ejecutar código antes de la compilación](build-script.md): genera módulos, compila C y descarga fuentes con `build.lua`.

## Programas

- [Leer, escribir y vigilar archivos](files.md): trabaja con archivos, directorios y rutas.
- [Leer archivos de configuración](settings.md): lee TOML, YAML, JSON, `.env` y variables de entorno.
- [Escribir una aplicación de línea de comandos](commands.md): analiza opciones, argumentos y subcomandos.
- [Servir HTTP](server.md): rutas, middleware y respuestas.
- [Llamar a una API HTTP](client.md): envía peticiones y lee las respuestas.
- [Usar una base de datos](database.md): SQLite, transacciones y migraciones.
- [Ejecutar cosas al mismo tiempo](tasks.md): tareas, grupos, canales y límites de tiempo.
- [Ejecutar otros programas](processes.md): inicia procesos y lee lo que escriben.
- [Analizar texto](parsing.md): patrones, expresiones regulares, analizadores y CSV.
- [Trabajar con fechas y zonas horarias](dates.md): analiza, formatea y convierte horas.
- [Guardar contraseñas y cifrar datos](secrets.md): contraseñas, hashes, claves y valores aleatorios.
- [Traducir un programa](translate.md): mensajes en varios idiomas, con plurales.
- [Renderizar texto y HTML](templates.md): plantillas con valores, y HTML que es seguro escribir.
