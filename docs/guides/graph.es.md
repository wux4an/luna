---
title: Ver cómo encajan los módulos
order: 25
---

# Ver cómo encajan los módulos

`luna graph` muestra cómo se compone un programa de módulos: qué módulo depende de cuál, qué viene de `@std` y de tus librerías, dónde están los ciclos y qué aporta cada pieza a un binario. Lee los mismos `require` literales que `luna build` encuentra en el bytecode, así que nunca ejecuta tu programa.

## Leer el árbol

Sin argumentos, `luna graph` dibuja la entrada del proyecto y lo que requiere. Un archivo también sirve: `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Cada módulo cuelga del primer módulo que lo requirió, en el orden de los `require`. `↑` marca un módulo que ya se muestra arriba, `↺` un require que cierra un ciclo (los ciclos se listan con su camino completo al final) y `◆` un módulo con código nativo. Los módulos de una librería muestran el paquete entre corchetes. Añade `--std` para expandir `@std`: sus módulos, sus partes internas y sus núcleos nativos. `--depth 2` conserva lo que está como máximo a dos `require` de la entrada, contados por el camino más corto (lo que la entrada requiere directamente siempre queda en 1); un módulo que perdió lo que requiere termina en `…`. Las marcas atenuadas dicen `generado` para un módulo que hizo `build.lua` y `no descargado` para una dependencia cuyos archivos no están en disco. El árbol cabe en el ancho de la terminal: un nombre largo se corta con `…` y una cadena profunda pliega su sangría en `…(+N)`.

## Elegir un formato

`--format` elige cómo se escribe el grafo:

| Formato | Qué obtienes |
|---|---|
| `tree` | el árbol de arriba, el predeterminado |
| `grouped` | los módulos del proyecto, luego los paquetes y `@std` en bloques, con quién los usa |
| `dot` | DOT de Graphviz, para otras herramientas |
| `json` | el mismo grafo con `version`, `nodes`, `edges` (con la línea de cada `require`) y `cycles`, para programas y agentes |
| `svg` | una imagen que dibuja luna, con `--layout down\|right\|radial` y `--style box\|dot` |
| `treemap` | un SVG cuyos rectángulos son lo que cada módulo añade a un binario |

Una imagen necesita `-o archivo` o una tubería: `luna graph --format svg -o modules.svg`. El SVG no tiene scripts, sigue el tema claro y oscuro, y cada módulo es un grupo con un título que muestra su nombre, paquete y ruta al pasar el ratón y, con `--sizes`, su tamaño y lo que ahorraría quitarlo.

## Encontrar quién usa un módulo

`--focus` conserva de lo que depende un módulo y lo que lo usa:

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## Ver cuánto pesa cada módulo

`--sizes` añade dos columnas: lo que cada módulo añade a un binario y lo que ahorraría quitarlo, que cuenta solo lo que nada más requiere. Los módulos Lua pesan su bytecode y los módulos nativos de `@std` su objeto compilado para el destino. Elígelos con `-t` y `-O` como en `luna build`; solo significan algo con `--sizes` (o `--format treemap`) y sin él son un error de uso.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B       471 B
│   ├── util                                                                    220 B       220 B
│   └── @std.tablex                                                           27.5 KB     27.5 KB
└── @std.int64 ◆                                                              41.3 KB     41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Ver los paquetes

`luna graph --deps` muestra los paquetes de `Luna.lock`, cada uno con su versión fijada y los módulos que provee, bajo los paquetes que lo requieren. Un paquete ya mostrado se marca `↑`, uno que vuelve a un paquete de arriba `↺` y uno que el lock no tiene `(no está en Luna.lock)`. Un proyecto que declara `[dependencies]` pero no tiene `Luna.lock` recibe un error que apunta a `luna tidy`.

## Qué conviene saber

- `luna graph` nunca descarga. Lee `Luna.lock` y lo que hay en `.luna/deps`: una dependencia cuyos archivos no están es un nodo marcado `no descargado` (`luna tidy` los descarga). No escribe nada en `.luna/`; solo corre el `build.lua` del proyecto, como `luna build`.
- Cada `require` literal es una arista, también el que está dentro de una función, así que un `require` perezoso (el que evita un ciclo al cargar, como el de `@std.tty` y `@std.color`) aparece como ciclo.
- Un módulo que no se encuentra, o un archivo que no compila, detiene el grafo con el error que daría `luna build`.
- `-o` nunca sobrescribe un módulo del programa.

## En el sitio de documentación

`luna doc` añade una página «Grafo de módulos» al sitio de un proyecto con entrada: el SVG y el árbol como texto, con cada nombre enlazado a la página de su módulo.
