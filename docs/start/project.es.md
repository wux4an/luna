---
title: Tu primer proyecto
order: 30
---

# Tu primer proyecto

Al terminar tendrás un proyecto con una prueba que pasa, un binario independiente en `dist/` y un binario para otra CPU.

Un proyecto es un directorio con un archivo `Luna.toml`. Luna encuentra el proyecto desde cualquier directorio que esté dentro de él. [Proyectos y raíces](../concepts/roots.md) explica cómo.

1. Crea un proyecto llamado `hello`.

   ```sh
   luna init hello
   ```

   ```text
   created project "hello" in hello
     Luna.toml
     README.md
     .gitignore
     .editorconfig
     .luarc.json
     src/main.lua
     src/greet.lua
     tests/greet_test.lua
     .git/  (an empty git repository)

   next steps:
     cd hello
     luna run
     luna test
     luna build
   ```

   `luna init` nunca sobrescribe un archivo. Estos son los archivos que escribe:

   | Archivo | Para qué sirve |
   |---|---|
   | `Luna.toml` | La configuración del proyecto: su nombre, su punto de entrada, su compilación y sus pruebas. Los valores por defecto están comentados. |
   | `src/main.lua` | El punto de entrada. `luna run` lo ejecuta, y `luna build` lo convierte en un binario. |
   | `src/greet.lua` | Un módulo. `src/main.lua` lo carga con `require("greet")`. |
   | `tests/greet_test.lua` | Una prueba. `luna test` la ejecuta e informa de cada fallo. |
   | `README.md`, `.gitignore` | Un readme, y los archivos que git ignora, como `dist/`. |
   | `.editorconfig`, `.luarc.json` | Configuración para editores: el estilo de código de `luna fmt`, y Lua 5.1 para LuaLS. |
   | `.git/` | Un repositorio git vacío. |

2. Ejecuta el punto de entrada.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Los argumentos después de `--` van al script. Pasa `Luna` como nombre:

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Ejecuta la prueba.

   ```sh
   luna test
   ```

   ```text
   tests/greet_test.lua (0.18 s)
     ✓ greets by name

   src/greet.lua (0.18 s)
     ✓ doc: greet.hello (block 1)

   2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
   ```

   Ahora rompe la prueba a propósito. En `tests/greet_test.lua`, cambia `"Hello, Luna!"` por `"Hello, Lua!"`, y luego ejecuta `luna test` otra vez:

   ```text
   tests/greet_test.lua (0.26 s)
     ✗ greets by name
         tests/greet_test.lua:5: expected "Hello, Lua!", got "Hello, Luna!"

   src/greet.lua (0.18 s)
     ✓ doc: greet.hello (block 1)

   failures:
     tests/greet_test.lua › greets by name
         tests/greet_test.lua:5: expected "Hello, Lua!", got "Hello, Luna!"
     = note: `luna --explain E0801`

   2 test(s) in 2 file(s): 1 passed, 1 failed (0.3 s)
   ```

   El fallo indica el archivo y la línea. Cambia el texto de nuevo a `"Hello, Luna!"` y la prueba vuelve a pasar.

4. Compila un binario.

   ```sh
   luna build
   ```

   ```text
   ☾ luna build  hello 0.1.0 · speed · linux/amd64
     ✓ resolve     lua: src/main.lua + 1 module
     ✓ compile     3 objects
     ✓ link        266 KB
   ● built hello 0.1.0 in 4.1 s
     dist/hello   266 KB
   ```

   En un terminal, `luna build` dibuja una línea viva abajo (una luna que se llena, una barra, el porcentaje y el paso que corre) y deja arriba cada paso terminado. En un pipe, en CI o con `NO_COLOR` no hay línea viva: los pasos son líneas simples. `-q` solo imprime errores.

   Luna escribe `dist/hello`. Ejecútalo en esta máquina, donde no hace falta Luna para correrlo:

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Compila el mismo proyecto para una máquina arm64.

   ```sh
   luna build -t linux/arm64 -o dist/hello-arm64
   ```

   ```text
   ☾ luna build  hello 0.1.0 · speed · linux/arm64
     ✓ resolve     lua: src/main.lua + 1 module
     ✓ compile     3 objects
     ✓ link        270 KB
   ● built hello 0.1.0 in 0.3 s
     dist/hello-arm64   270 KB
   ```

   La primera compilación para un target tarda unos segundos. Luna compila el runtime de Lua para ese target una vez y lo guarda en una caché. La cabecera ELF del archivo indica la CPU:

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   Este binario se ejecuta en una máquina Linux arm64, no en esta x86_64. [Targets](../concepts/targets.md) lista los targets para los que compila luna.

Siguiente: [Configura tu editor](editors.md).
