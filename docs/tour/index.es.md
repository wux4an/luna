---
title: Un recorrido por Lua
order: 20
---

# Un recorrido por Lua

Este recorrido enseña el Lua que ejecuta luna. Es para lectores que conocen otro lenguaje de programación y nunca han usado Lua. Cada página tiene ejemplos con los resultados que se muestran. Ejecútalos, cámbialos y observa qué pasa.

Luna ejecuta Lua 5.1. Las versiones posteriores de Lua añaden funciones que Lua 5.1 no tiene, así que el código escrito para ellas puede no ejecutarse aquí. La página [Trampas de Lua 5.1](gotchas.md) enumera las diferencias que más sorprenden a la gente.

Para ejecutar un ejemplo, guárdalo en un archivo y pasa ese archivo a `luna run`:

```sh
luna run example.lua
```

Las páginas siguen este orden:

1. [Valores y cadenas](values.md)
2. [Tablas](tables.md)
3. [Funciones y clausuras](functions.md)
4. [Control de flujo y bucles](control.md)
5. [Errores](errors.md)
6. [Módulos y require](modules.md)
7. [Metatablas y objetos](objects.md)
8. [Corrutinas](coroutines.md)
9. [Trampas de Lua 5.1](gotchas.md)
