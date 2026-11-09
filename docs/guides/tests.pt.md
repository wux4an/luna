---
title: Organizar e filtrar testes
order: 20
---

# Organizar e filtrar testes

`luna test` encontra os arquivos de teste de um projeto, roda cada um em seu próprio processo e imprime os resultados. Este guia mostra como dar nomes aos arquivos, agrupar os testes, rodar alguns deles e definir os limites.

## Dar nomes aos arquivos de teste

Dê a um arquivo de teste o nome `test_*.lua` ou `*_test.lua`. Em um diretório, `luna test` encontra esses arquivos em qualquer profundidade, exceto em diretórios ocultos. Em um projeto, ele procura em `tests` e `src` por padrão. A chave `[test] paths` do `Luna.toml` muda essa lista.

Um arquivo que você passa na linha de comando roda, qualquer que seja o nome:

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Escrever um teste

Um arquivo de teste requer [`@std.test`] e chama `test` com um nome e uma função. Dentro da função, `test.eq` compara dois valores, em profundidade. Ele falha quando eles diferem:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Rodar o arquivo imprime uma linha para cada teste:

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Agrupar testes com describe

[`test.describe`] agrupa testes sob um nome. O nome de cada teste vira `grupo > teste`, e o filtro usa esse nome completo. Um grupo pode conter grupos. [`test.before_each`] roda a sua função antes de cada teste do grupo, e [`test.after_each`] roda uma depois de cada teste:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
  local name
  test.before_each(function() name = "Luna" end)

  test("says hello", function()
    test.eq(greet.hello(name), "Hello, Luna!")
  end)
end)
```

## Rodar um teste para cada caso

[`test.each`] cria um teste para cada caso de uma lista. Um caso é uma tabela. O campo `name` dela dá nome ao teste. Sem um nome, o teste se chama `case 1`, `case 2` e assim por diante:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.each({
  { name = "Ada", want = "Hello, Ada!" },
  { name = "Bo", want = "Hello, Bo!" },
}, function(case)
  test.eq(greet.hello(case.name), case.want)
end)
```

## Pular um teste ou marcá-lo como pendente

[`test.skip`] mantém um teste no arquivo sem executá-lo. [`test.todo`] nomeia um teste que você ainda precisa escrever. Os dois são reportados, e nenhum deles faz a execução falhar. [`test.only`] roda apenas os testes marcados com ele, e pula os outros do arquivo. Remova o `only` antes de fazer commit:

```text
tests/features_test.lua (0.08 s)
  ✓ greet > says hello
  ✓ greet > Ada
  ✓ greet > Bo
  - greet > needs a terminal (skipped)
  - greet > greets in Spanish (todo)
  ✗ errors > raises on a number
      tests/features_test.lua:21: expected an error

failures:
  tests/features_test.lua › errors > raises on a number
      tests/features_test.lua:21: expected an error
      = help: found by the linter: L1003 param-type-mismatch: Cannot assign `integer` to parameter `string`.
  = note: `luna --explain E0801`

4 test(s) in 1 file(s): 3 passed, 1 failed, 1 skipped, 1 todo (5.3 s)
```

O teste que falha nesta saída é `errors > raises on a number`. A função dele não gera erro, então [`test.raises`] falha. O linter adiciona a linha `help:` porque a chamada passa um número onde a função recebe uma string. O código de saída da execução é `1`.

## Rodar os testes cujo nome casa

`--filter` recebe um padrão Lua. O luna roda apenas os testes cujo nome completo casa com ele. No padrão, escape os caracteres `-`, `.` e `(` com `%`:

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Rodar arquivos em paralelo e definir um limite de tempo

`-j` define quantos arquivos rodam ao mesmo tempo. `--timeout` define o número de segundos que um arquivo pode rodar. Um arquivo que roda mais tempo é interrompido e falha:

```sh
luna test -j 4 --timeout 10
```

Sem essas opções, o luna usa as configurações `[test]` do `Luna.toml`. Os padrões são um arquivo por núcleo e 60 segundos. Veja [Luna.toml](../reference/toml.md).

## Comparar um valor com um snapshot

[`test.snapshot`] compara um valor com o texto que uma execução anterior guardou. A primeira execução grava o snapshot ao lado do arquivo de teste, em `__snapshots__`. Quando a saída muda de propósito, rode `luna test --update-snapshots` para gravar o texto alterado:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Verificar os exemplos da documentação

Os exemplos nos comentários de documentação e nos guias também rodam como testes. Na saída acima, `src/greet.lua` roda `doc: greet.hello (block 1)`. Veja [Documentar o seu código](document.md).

## O que pode dar errado

Cada problema tem um código. Rode `luna --explain` com o código para o texto completo.

| Código | Significado | O que fazer |
|---|---|---|
| `E0801` | Um teste falhou: uma asserção não se verificou, ou o teste gerou um erro. | Leia o valor esperado e o valor real na mensagem. |
| `E0802` | O processo de um arquivo terminou com erro ou sinal. | Rode o arquivo sozinho com `luna test <file>` e leia o erro. |
| `E0803` | Um arquivo passou do limite de tempo. | Aumente `--timeout`, ou torne o teste lento mais rápido. |
| `E0804` | Um arquivo terminou antes de informar seus resultados, por exemplo depois de `os.exit`. | Remova a chamada a `os.exit` do teste. |

Sem um arquivo que case com o padrão, `luna test` imprime `no tests found` e termina com `0`. Veja [Solução de problemas](../help/troubleshooting.md).

## Veja também

- [Medir o desempenho do código](bench.md): os benchmarks dos arquivos `*_bench.lua`.
- [`@std.test`]: todas as funções do módulo de teste.
