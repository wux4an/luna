---
title: Datos curiosos
order: 50
---

# Datos curiosos

Estos datos son pequeños, y cada uno es cierto para luna hoy. Están reunidos aquí para que los encuentres cuando los necesites.

## La versión

`luna --version` imprime `luna 0.1.0 creciente (3f9c2a1)`: la versión hacia la que se trabaja, `creciente` (como la luna) para una build de un commit que no es un release, y el commit. Un release imprime solo `luna 0.1.0 (3f9c2a1)`. `luna version` imprime la misma línea y `luna version --verbose` todos los campos: el commit, las versiones de Lua y de LLVM, el target y la API del backend (la interfaz entre las dos capas de luna).

## Nombres de las herramientas

Un enlace simbólico llamado `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` o `readelf` hace que luna actúe como esa herramienta. El enlace basta. Luna encuentra sus propios archivos desde su ubicación real, así que el enlace puede estar en cualquier directorio:

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Autocompletado de la shell

`luna completion bash`, `luna completion zsh` y `luna completion fish` imprimen un script de autocompletado para cada shell. Escríbelo en el lugar donde tu shell busca los autocompletados, y la shell completará los comandos y flags de luna.

## Idiomas

La ayuda de luna y sus mensajes siguen la variable `LUNA_LANG`. El valor `es` da español, y también están disponibles `fr`, `it`, `pt`, `ro` y `ca`. La línea de versión no se traduce:

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Las explicaciones aceptan nombres además de códigos

`luna --explain` acepta un código de error, como `E0201`, y acepta el nombre del código, como `call-nil`. Ambos dan la misma explicación.

## Los argumentos del script

En un script, `arg[0]` es el nombre que escribiste, y `arg[1]` y los demás son los argumentos. Los mismos valores llegan por `...` en el fragmento principal. Un script ejecutado como `luna run digest.lua access.log` ve `digest.lua` como `arg[0]` y `access.log` como `arg[1]`.

## Los ejemplos en los comentarios son pruebas

`luna test` también ejecuta los ejemplos de los comentarios de documentación de tus módulos. Un comentario que muestra `greet.hello("Luna") --> "Hello, Luna!"` se comprueba en cada ejecución. [Tu primer proyecto](../start/project.md) muestra uno de ellos como prueba que pasa.

## Nombres de Lua 5.1 que todavía existen

`unpack` es una función global en luna, como en Lua 5.1, y `table.unpack` no lo es. Las funciones obsoletas `table.getn` y `math.mod` todavía existen. En tu código, escribe `#` en lugar de `table.getn`, y `math.fmod` en lugar de `math.mod`.

## El ejecutable es grande a propósito

El archivo `luna` ocupa unos 257 MiB, porque el compilador está dentro. [Un solo binario](../concepts/binary.md) explica esa decisión.

Consulta también: [Trampas de Lua 5.1](../tour/gotchas.md) para las diferencias que más importan.
