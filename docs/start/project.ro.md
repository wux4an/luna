---
title: Primul tău proiect
order: 30
---

# Primul tău proiect

Până la final ai un proiect cu un test care trece, un binar independent în `dist/` și un binar pentru un alt procesor.

Un proiect este un director cu un fișier `Luna.toml`. Luna găsește proiectul din orice director din interiorul lui. [Proiecte și rădăcini](../concepts/roots.md) explică cum.

1. Creează un proiect numit `hello`.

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

   `luna init` nu suprascrie niciodată un fișier. Acestea sunt fișierele pe care le scrie:

   | Fișier | Pentru ce este |
   |---|---|
   | `Luna.toml` | Setările proiectului: numele, punctul de intrare, secțiunea [compilare] și testele. Valorile implicite sunt comentate. |
   | `src/main.lua` | Punctul de intrare. `luna run` îl rulează, iar `luna build` îl transformă într-un binar. |
   | `src/greet.lua` | Un modul. `src/main.lua` îl încarcă cu `require("greet")`. |
   | `tests/greet_test.lua` | Un test. `luna test` îl rulează și raportează fiecare eșec. |
   | `README.md`, `.gitignore` | Un fișier readme, și fișierele pe care git le ignoră, de exemplu `dist/`. |
   | `.editorconfig`, `.luarc.json` | Setări pentru editoare: stilul de cod al `luna fmt`, și Lua 5.1 pentru LuaLS. |
   | `.git/` | Un depozit git gol. |

2. Rulează punctul de intrare.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Argumentele de după `--` merg către script. Trimite `Luna` ca nume:

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Rulează testul.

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

   Acum strici testul intenționat. În `tests/greet_test.lua`, schimbă `"Hello, Luna!"` în `"Hello, Lua!"`, apoi rulează din nou `luna test`:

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

   Eșecul numește fișierul și linia. Pune textul la loc, la `"Hello, Luna!"`, și testul trece din nou.

4. Compilează un binar.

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

   Pe un terminal, `luna build` desenează jos o linie vie (o lună care se umple, o bară, procentul și pasul care rulează) și păstrează deasupra fiecare pas încheiat. Într-un pipe, în CI sau cu `NO_COLOR` nu există linie vie: pașii sunt linii simple. `-q` arată doar erorile.

   Luna scrie `dist/hello`. Rulează-l pe această mașină; nu ai nevoie de Luna ca să-l rulezi:

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Compilează același proiect pentru o mașină arm64.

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

   Prima compilare pentru o țintă durează câteva secunde. Luna compilează runtime-ul Lua pentru acea țintă o singură dată și îl păstrează într-un cache. Antetul ELF al fișierului numește procesorul:

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   Acest binar rulează pe o mașină Linux arm64, nu pe cea x86_64 de aici. [Ținte](../concepts/targets.md) listează țintele pentru care compilează luna.

Urmează: [Configurează editorul](editors.md).
