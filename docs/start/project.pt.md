---
title: Seu primeiro projeto
order: 30
---

# Seu primeiro projeto

Ao final, você tem um projeto com um teste passando, um binário independente em `dist/` e um binário para outra CPU.

Um projeto é um diretório com um arquivo `Luna.toml`. O luna encontra o projeto a partir de qualquer diretório dentro dele. [Projetos e raízes](../concepts/roots.md) explica como.

1. Crie um projeto chamado `hello`.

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

   `luna init` nunca sobrescreve um arquivo. Estes são os arquivos que ele grava:

   | Arquivo | Para que serve |
   |---|---|
   | `Luna.toml` | As configurações do projeto: o nome, o ponto de entrada, o build e os testes. Os padrões estão comentados. |
   | `src/main.lua` | O ponto de entrada. `luna run` o executa, e `luna build` o transforma em um binário. |
   | `src/greet.lua` | Um módulo. `src/main.lua` o carrega com `require("greet")`. |
   | `tests/greet_test.lua` | Um teste. `luna test` o executa e relata cada falha. |
   | `README.md`, `.gitignore` | Um README, e os arquivos que o git ignora, como `dist/`. |
   | `.editorconfig`, `.luarc.json` | Configurações para editores: o estilo de código do `luna fmt`, e Lua 5.1 para o LuaLS. |
   | `.git/` | Um repositório git vazio. |

2. Rode o ponto de entrada.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Os argumentos depois de `--` vão para o script. Passe `Luna` como nome:

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Rode o teste.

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

   Agora quebre o teste de propósito. Em `tests/greet_test.lua`, troque `"Hello, Luna!"` por `"Hello, Lua!"`, e rode `luna test` de novo:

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

   A falha indica o arquivo e a linha. Volte o texto para `"Hello, Luna!"` e o teste passa de novo.

4. Gere um binário.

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

   Em um terminal, `luna build` desenha uma linha viva embaixo (uma lua que se enche, uma barra, a porcentagem e o passo em execução) e deixa acima cada passo concluído. Em um pipe, no CI ou com `NO_COLOR` não há linha viva: os passos são linhas simples. `-q` imprime só erros.

   O luna grava `dist/hello`. Rode-o nesta máquina, onde o Luna não é necessário para executá-lo:

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Gere o mesmo projeto para uma máquina arm64.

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

   O primeiro build para um alvo leva alguns segundos. O luna compila o runtime do Lua para esse alvo uma vez e o guarda em um cache. O cabeçalho ELF do arquivo indica a CPU:

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   Este binário roda em uma máquina Linux arm64, não nesta x86_64. [Alvos](../concepts/targets.md) lista os alvos para os quais o luna gera.

Próximo: [Configure seu editor](editors.md).
