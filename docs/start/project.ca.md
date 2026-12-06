---
title: El primer projecte
order: 30
---

# El primer projecte

Quan acabeu, teniu un projecte amb una prova que passa, un binari autònom a `dist/` i un binari per a una altra CPU.

Un projecte és un directori amb un fitxer `Luna.toml`. Luna troba el projecte des de qualsevol directori que hi hagi dins. [Projectes i arrels](../concepts/roots.md) explica com.

1. Creeu un projecte anomenat `hello`.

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

   `luna init` mai sobreescriu un fitxer. Aquests són els fitxers que escriu:

   | Fitxer | Per a què serveix |
   |---|---|
   | `Luna.toml` | La configuració del projecte: el seu nom, la seva entrada, la compilació i les proves. Els valors per defecte estan comentats. |
   | `src/main.lua` | L'entrada. `luna run` l'executa, i `luna build` la converteix en un binari. |
   | `src/greet.lua` | Un mòdul. `src/main.lua` el carrega amb `require("greet")`. |
   | `tests/greet_test.lua` | Una prova. `luna test` l'executa i informa de cada fallada. |
   | `README.md`, `.gitignore` | Un readme, i els fitxers que git ignora, com `dist/`. |
   | `.editorconfig`, `.luarc.json` | Configuració per a editors: l'estil de codi de `luna fmt`, i Lua 5.1 per a LuaLS. |
   | `.git/` | Un repositori git buit. |

2. Executeu l'entrada.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Els arguments després de `--` van al script. Passeu `Luna` com a nom:

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Executeu la prova.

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

   Ara trenqueu la prova a propòsit. A `tests/greet_test.lua`, canvieu `"Hello, Luna!"` per `"Hello, Lua!"`, i després torneu a executar `luna test`:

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

   La fallada indica el fitxer i la línia. Torneu el text a `"Hello, Luna!"` i la prova tornarà a passar.

4. Compileu un binari.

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

   En un terminal, `luna build` dibuixa una línia viva a baix (una lluna que s'omple, una barra, el percentatge i el pas que s'executa) i deixa a dalt cada pas acabat. En un pipe, en CI o amb `NO_COLOR` no hi ha línia viva: els passos són línies simples. `-q` només imprimeix errors.

   Luna escriu `dist/hello`. Executeu-lo en aquesta màquina; no cal Luna per executar-lo:

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Compileu el mateix projecte per a una màquina arm64.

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

   La primera compilació per a un objectiu triga uns segons. Luna compila el runtime de Lua per a aquest objectiu una sola vegada i el guarda a la memòria cau. La capçalera ELF del fitxer indica la CPU:

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   Aquest binari s'executa en una màquina Linux arm64, no en aquesta x86_64. [Objectius](../concepts/targets.md) enumera els objectius per als quals compila luna.

Següent: [Configurar l'editor](editors.md).
