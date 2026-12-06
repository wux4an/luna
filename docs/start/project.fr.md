---
title: Votre premier projet
order: 30
---

# Votre premier projet

À la fin, vous avez un projet avec un test qui passe, un binaire autonome dans `dist/`, et un binaire pour un autre processeur.

Un projet est un dossier qui contient un fichier `Luna.toml`. Luna trouve le projet depuis n'importe quel dossier à l'intérieur. [Projets et racines](../concepts/roots.md) explique comment.

1. Créez un projet nommé `hello`.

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

   `luna init` n'écrase jamais un fichier. Voici les fichiers qu'il écrit :

   | Fichier | À quoi il sert |
   |---|---|
   | `Luna.toml` | Les réglages du projet : son nom, son point d'entrée, sa compilation et ses tests. Les valeurs par défaut sont en commentaire. |
   | `src/main.lua` | Le point d'entrée. `luna run` le lance, et `luna build` en fait un binaire. |
   | `src/greet.lua` | Un module. `src/main.lua` le charge avec `require("greet")`. |
   | `tests/greet_test.lua` | Un test. `luna test` le lance et signale chaque échec. |
   | `README.md`, `.gitignore` | Un fichier de présentation, et les fichiers que git ignore, comme `dist/`. |
   | `.editorconfig`, `.luarc.json` | Réglages pour les éditeurs : le style de code de `luna fmt`, et Lua 5.1 pour LuaLS. |
   | `.git/` | Un dépôt git vide. |

2. Lancez le point d'entrée.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Les arguments après `--` vont au script. Passez `Luna` comme nom :

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Lancez le test.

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

   Cassez maintenant le test exprès. Dans `tests/greet_test.lua`, remplacez `"Hello, Luna!"` par `"Hello, Lua!"`, puis relancez `luna test` :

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

   L'échec donne le nom du fichier et la ligne. Remettez le texte `"Hello, Luna!"`, et le test passe de nouveau.

4. Compilez un binaire.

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

   Sur un terminal, `luna build` dessine une ligne vivante en bas (une lune qui se remplit, une barre, le pourcentage et l'étape en cours) et garde au-dessus chaque étape terminée. Dans un tube, en CI ou avec `NO_COLOR`, il n'y a pas de ligne vivante : les étapes sont des lignes simples. `-q` n'affiche que les erreurs.

   Luna écrit `dist/hello`. Lancez-le sur cette machine : Luna n'est pas nécessaire pour l'exécuter :

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Compilez le même projet pour une machine arm64.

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

   La première compilation pour une cible prend quelques secondes. Luna compile le runtime Lua pour cette cible une seule fois, et le garde dans un cache. L'en-tête ELF du fichier nomme le processeur :

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   Ce binaire tourne sur une machine Linux arm64, pas sur cette machine x86_64. [Cibles](../concepts/targets.md) liste les cibles pour lesquelles luna compile.

Suite : [Configurer votre éditeur](editors.md).
