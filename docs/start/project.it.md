---
title: Il tuo primo progetto
order: 30
---

# Il tuo primo progetto

Alla fine avrai un progetto con un test che passa, un binario autonomo in `dist/` e un binario per un'altra CPU.

Un progetto è una directory con un file `Luna.toml`. Luna trova il progetto da qualsiasi directory al suo interno. [Progetti e radici](../concepts/roots.md) spiega come.

1. Crea un progetto chiamato `hello`.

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

   `luna init` non sovrascrive mai un file. Questi sono i file che scrive:

   | File | A cosa serve |
   |---|---|
   | `Luna.toml` | Le impostazioni del progetto: il suo nome, il suo punto di ingresso, la compilazione e i test. I valori di default sono commentati. |
   | `src/main.lua` | Il punto di ingresso. `luna run` lo esegue, e `luna build` ne fa un binario. |
   | `src/greet.lua` | Un modulo. `src/main.lua` lo carica con `require("greet")`. |
   | `tests/greet_test.lua` | Un test. `luna test` lo esegue e segnala ogni errore. |
   | `README.md`, `.gitignore` | Un readme, e i file che git ignora, come `dist/`. |
   | `.editorconfig`, `.luarc.json` | Impostazioni per gli editor: lo stile del codice di `luna fmt`, e Lua 5.1 per LuaLS. |
   | `.git/` | Un repository git vuoto. |

2. Esegui il punto di ingresso.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Gli argomenti dopo `--` vanno allo script. Passa `Luna` come nome:

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Esegui il test.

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

   Ora rompi il test di proposito. In `tests/greet_test.lua`, cambia `"Hello, Luna!"` in `"Hello, Lua!"`, poi esegui di nuovo `luna test`:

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

   Il fallimento indica il file e la riga. Rimetti il testo come `"Hello, Luna!"` e il test passa di nuovo.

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

   Su un terminale, `luna build` disegna una riga viva in basso (una luna che si riempie, una barra, la percentuale e il passo in corso) e tiene sopra ogni passo finito. In una pipe, in CI o con `NO_COLOR` non c'è la riga viva: i passi sono righe semplici. `-q` stampa solo gli errori.

   Luna scrive `dist/hello`. Eseguilo su questa macchina: per farlo girare non serve Luna:

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Compila lo stesso progetto per una macchina arm64.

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

   La prima compilazione per un target richiede qualche secondo. Luna compila il runtime Lua per quel target una sola volta e lo conserva in una cache. L'intestazione ELF del file indica la CPU:

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   Questo binario gira su una macchina Linux arm64, non su questa x86_64. [Target](../concepts/targets.md) elenca i target per cui luna compila.

Avanti: [Configura il tuo editor](editors.md).
