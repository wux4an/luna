---
title: Un recorrido por Lua
order: 20
---

# Un recorrido por Lua

Este recorrido enseña todo el lenguaje Lua 5.1 que ejecuta luna. Es para lectores que conocen otro lenguaje de programación y no han usado Lua antes. Al terminar podrás leer y escribir cualquier programa en Lua 5.1, y sabrás cómo se comporta cada función del lenguaje.

Cada página tiene ejemplos cortos con los resultados a la vista. Ejecútalos, cámbialos y observa qué pasa. Cada página se entiende por sí sola, así que puedes leerlas en cualquier orden, pero el orden de abajo va de lo básico a lo avanzado.

Luna ejecuta Lua 5.1. Las versiones posteriores de Lua añaden funciones que Lua 5.1 no tiene, así que el código escrito para ellas puede no ejecutarse aquí. La página [Trampas de Lua 5.1](gotchas.md) enumera las diferencias que más sorprenden a la gente.

Para ejecutar un ejemplo, guárdalo en un archivo y pasa ese archivo a `luna run`:

```sh
luna run example.lua
```

Las páginas siguen este orden:

1. [Valores y tipos](values.md)
2. [Variables, ámbito y operadores](variables.md)
3. [Tablas](tables.md)
4. [Funciones](functions.md)
5. [Control de flujo](control.md)
6. [Cadenas y patrones](strings.md)
7. [Errores](errors.md)
8. [Módulos y require](modules.md)
9. [Metatablas y objetos](objects.md)
10. [Corrutinas](coroutines.md)
11. [Trampas de Lua 5.1](gotchas.md)

El comando `luna --tour` sirve en tu computadora la documentación de luna, incluido este recorrido.

Siguiente: [Valores y tipos](values.md).
