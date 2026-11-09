---
title: Reiniciar en cada guardado
order: 10
---

# Reiniciar en cada guardado

`luna run --watch` reinicia un script cuando cambia un archivo que el script cargó. `luna test --watch` vuelve a ejecutar los archivos de prueba afectados de la misma forma. Úsalos mientras cambias código, para que la salida siempre coincida con los archivos del disco.

## Reiniciar un script

Inicia el script con `--watch`:

```sh
luna run --watch app.lua
```

Luna ejecuta el script, y después espera. Cuando guardas un archivo que el script cargó, luna vuelve a ejecutar el script. Pulsa `Ctrl-C` para detener el vigilante. Así es una sesión después de un guardado que cambia `app.lua`:

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

Si el script falla, luna muestra el error y sigue vigilando. Guarda la corrección, y luna vuelve a ejecutar el script.

## Ejecutar la entrada del proyecto

En un proyecto, omite el archivo. Luna ejecuta la entrada de `[build] entry`, que por defecto es `src/main.lua`:

```sh
luna run --watch
```

Luna también reinicia el script cuando cambia `Luna.toml`.

## Limpiar la pantalla antes de cada ejecución

Añade `--clear` para que cada ejecución empiece con la pantalla vacía:

```sh
luna run --watch --clear
```

## Ejecutar las pruebas en cada guardado

`luna test --watch` ejecuta los archivos de prueba una vez. Después, vuelve a ejecutar solo los archivos de prueba que cargan un archivo modificado, y los archivos de prueba que se añaden:

```sh
luna test --watch
```

Añade `--clear` de la misma forma: `luna test --watch --clear`.

## Qué puede salir mal

- Un cambio en un archivo que el script no carga no reinicia el script. Luna vigila los módulos de Lua que el script carga con `require`, y los archivos que lee [`@std.embed`]. Un archivo que el script abre con [`@std.fs`] no se vigila.
- Un archivo de prueba que no carga un archivo modificado no vuelve a ejecutarse.

## Ver también

- [Organizar y filtrar pruebas](tests.md): las opciones de `luna test`.
- [Leer, escribir y vigilar archivos](files.md): vigilar un directorio desde tu propio código.
