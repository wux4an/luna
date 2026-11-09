---
title: Solução de problemas
order: 20
---

# Solução de problemas

Cada seção começa com o texto que o luna imprime, copiado de uma execução real. Depois vêm a causa e a correção. As mensagens do próprio luna seguem o `LUNA_LANG`, e os códigos permanecem os mesmos. As mensagens abaixo estão em inglês.

## Comando ou opção desconhecidos

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Causa: o nome do comando não é um que o luna tenha. Quando o luna encontra um nome parecido, ele sugere esse nome.

Correção: leia os comandos com `luna --help`, e as opções de um comando com `luna <comando> --help`. O código de saída é `2`.

## Um script não é encontrado

```text
luna: cannot open missing.lua: No such file or directory
```

Causa: o caminho está errado. Um caminho relativo começa no diretório atual.

Correção: confira o caminho, ou execute o comando a partir do diretório que contém o script.

## Um módulo não é encontrado

```text
error[E0301]: module not found: helper
  --> main.lua:1
   |
 1 | local helper = require("helper")
   | ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: searched in:
    ./helper.lua
    ./lib/helper.lua
   = note: `luna --explain E0301`
```

Causa: `require("helper")` procura `helper.lua` ao lado do script de entrada e, depois, no diretório `lib/` dele. A mensagem lista os lugares onde ele procurou.

Correção: mova `helper.lua` para o lado do script de entrada, ou para `lib/`. Ou mude o nome no `require`. Os módulos de `@std` têm o nome `@std.<nome>`, como em `require("@std.fs")`.

## Um campo é nil

```text
error[E0204]: attempt to call field 'raed' (a nil value)
  --> typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `luna --explain E0204`
   = help: found by the linter: L1002 undefined-field: Undefined field `raed`.
stack traceback:
	typo.lua:2: in main chunk
```

Causa: `fs.raed` não é um campo do módulo. O nome está com erro de digitação. O linter encontrou o campo e informa isso na linha `help:`.

Correção: confira a grafia na referência do módulo. Por exemplo, `fs.read` lê um arquivo. A linha `help:` aparece apenas quando o luna consegue executar o linter. Ele precisa de `HOME` ou `LUNA_CACHE_DIR` definidos, e `LUNA_LINT` não pode ser `off`.

## Uma string não está fechada

```text
error[E0103]: unfinished string near '"unclosed'
  --> syntax.lua:1:7
   |
 1 | print("unclosed
   |       ^^^^^^^^^
   |
   = note: `luna --explain E0103`
   = help: found by the linter: L1000 parse-error: Missed symbol `"`.
```

Causa: a string começa com `"` e nenhum `"` a fecha naquela linha.

Correção: feche a string. Para um texto que ocupa várias linhas, use uma string longa, que começa com `[[` e termina com `]]`.

## O Luna.toml é recusado

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Causa: o nome de um pacote usa letras minúsculas, dígitos, `_` e `-`, e começa com uma letra. O nome `Hello` quebra a regra.

Correção: escreva `name = "hello"`. Um projeto sem uma tabela `[package]` falha com `Luna.toml: package: required table` e o código `E0603`. Cada chave e os seus valores permitidos estão em [Luna.toml](../reference/toml.md).

## Um alvo é recusado

```text
error[E0403]: windows/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Causa: o luna gera apenas binários Linux. Windows, macOS e WebAssembly estão planejados.

Correção: gere para um dos alvos de [Alvos e modos de otimização](../reference/targets.md).

## Um arquivo de saída para vários alvos

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Causa: `-o` nomeia um único arquivo. Vários alvos precisam de um arquivo cada um.

Correção: remova o `-o`, ou execute o `luna build` uma vez para cada alvo, com o seu próprio `-o`.

## Sem lugar para o cache

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Causa: o `luna build` guarda o seu cache em um diretório. Ele usa `LUNA_CACHE_DIR`, depois `XDG_CACHE_HOME` e depois `HOME`. Nenhuma dessas variáveis está definida em um ambiente vazio, como o de `env -i`.

Correção: defina `HOME`, ou defina `LUNA_CACHE_DIR` com um diretório onde você possa gravar. Veja [Variáveis de ambiente](../reference/environment.md).

## Nenhum teste encontrado

```text
no tests found
```

Causa: nenhum arquivo do diretório se chama `test_*.lua` ou `*_test.lua`. Nesse caso, o luna sai com `0`, então uma verificação em um script não falha.

Correção: nomeie os arquivos de teste como `*_test.lua`, ou passe um arquivo diretamente ao `luna test`: `luna test tests/greet_test.lua`.

## Um arquivo de teste não existe

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Causa: o caminho dado ao `luna test` não existe.

Correção: confira o caminho. Um caminho relativo começa no diretório atual.

## Um teste falha

```text
sample_test.lua (0.10 s)
  ✗ adds
      sample_test.lua:2: expected 3, got 2
  ✓ works

failures:
  sample_test.lua › adds
      sample_test.lua:2: expected 3, got 2
  = note: `luna --explain E0801`

2 test(s) in 1 file(s): 1 passed, 1 failed (0.1 s)
```

Causa: uma asserção não se confirmou, ou o teste lançou um erro. A linha é a da asserção. A mensagem diz o que se esperava e o que veio.

Correção: corrija o código, ou o valor esperado se a expectativa estiver errada. O código `E0801` é explicado por `luna --explain E0801`.

## O formatador mudaria um arquivo

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Causa: `luna fmt --check` compara cada arquivo com o seu texto formatado. Ele nomeia os arquivos que diferem e sai com `1`.

Correção: execute `luna fmt` sem `--check`, que grava o texto formatado. Depois execute `luna fmt --check` de novo.

## Erro de execução com traceback

Um script que falha imprime o erro com o seu código, e depois um traceback. O traceback lista as linhas que estavam em execução, a última primeiro. Veja [Códigos de erro e de lint](../reference/codes.md) para o código.

## Veja também

- [O comando luna](../reference/cli.md): cada comando e opção.
- [Códigos de erro e de lint](../reference/codes.md): o que cada código significa.
