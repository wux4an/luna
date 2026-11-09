---
title: Configurar o linter
order: 40
---

# Configurar o linter

`luna lint` verifica o código Lua em busca de erros, equívocos e estilo. Cada achado tem um código, um nome, um grupo e um nível. O nível decide se o achado é um erro, um aviso ou fica em silêncio. Este guia mostra como ler os achados, mudar os níveis e corrigir o que o luna consegue corrigir.

## Rodar o linter

Rode `luna lint` em um projeto (um diretório com `Luna.toml`, ou dentro dele) para verificar os arquivos. Fora de um projeto, `luna lint` sem caminhos falha com o erro `E0612`; informe os arquivos ou diretórios a verificar. Dê um caminho para verificar apenas esse arquivo ou diretório:

```sh
luna lint
luna lint src/typo.lua
```

Este arquivo tem um campo escrito errado, `raed` em vez de `read`:

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

A saída padrão mostra o código, a linha do código e uma nota com o nome e o grupo:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

A opção `--format short` imprime uma linha para cada achado. Ela é útil em editores e em scripts:

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Use `luna --explain` com o código ou o nome para ler o que o lint significa e como corrigi-lo. Por exemplo, `luna --explain L1002` e `luna --explain undefined-field` explicam o mesmo lint.

## Mudar o nível em uma execução

Cada opção recebe um código, um nome ou um grupo:

- `-A` (allow) silencia o lint.
- `-W` (warn) o reporta como aviso.
- `-D` (deny) o transforma em erro.

`-D warnings` transforma todos os avisos em erros. Use isso em CI para que um aviso falhe a compilação. Este arquivo tem uma variável local não usada:

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

O mesmo arquivo com `-A unused-local` não gera saída:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

O código de saída de `luna lint` é `1` quando há um erro, e `0` caso contrário. Avisos não mudam o código de saída, a menos que `-D` os transforme em erros. A saída padrão do mesmo arquivo mostra o aviso:

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Definir os níveis no Luna.toml

Defina os níveis de um projeto em `[lint.levels]`. Uma chave é um código, um nome ou um grupo, e o valor é `"allow"`, `"warn"` ou `"deny"`:

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

As opções da linha de comando têm precedência sobre o `Luna.toml`. Os grupos e os níveis padrão estão em [Códigos de erro e de lint](../reference/codes.md).

## Silenciar uma linha

Quando um achado está correto para uma linha, silencie-o com um comentário acima da linha. Use o nome do lint depois dos dois-pontos:

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

Com o comentário, `luna lint` não reporta nada para este arquivo:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Corrigir o que o luna consegue corrigir

`luna lint --fix` aplica as correções seguras. Depois, reporta o que sobrou. Por exemplo, ele remove `= nil` de uma variável local que começa sem valor, e transforma `not (x == 2)` em `x ~= 2`. Antes da correção, o arquivo era:

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Depois da correção, o arquivo fica assim:

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Parar uma compilação por causa de um erro

`luna build` roda o linter antes de compilar um programa. Um achado com o nível `deny` interrompe a compilação, e ela reporta o achado com o código `E0412`:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Corrija o achado, ou compile com `--no-lint` quando precisar compilar o programa mesmo assim. O mesmo vale para `luna run` e `luna test`: após uma falha, eles mostram a linha de ajuda do linter, e `--no-lint` desliga isso.

## Ignorar arquivos

Adicione padrões glob em `exclude` dentro de `[lint]` para ignorar arquivos e diretórios. Os padrões são relativos ao projeto:

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` lista os nomes globais que o projeto define. O linter não os reporta como indefinidos.

## O que pode dar errado

- `luna lint` não reporta nada para um arquivo que tem um problema: confira se o arquivo está dentro dos caminhos que você informou e se `exclude` não o casa.
- O linter precisa de um diretório de cache. Sem `HOME`, `LUNA_CACHE_DIR` ou `XDG_CACHE_HOME`, ele para com um erro. Veja [Variáveis de ambiente](../reference/environment.md).
- `LUNA_LINT=off` desliga as verificações em `luna build`, `luna run` e `luna test`. `luna lint` continua rodando.

## Veja também

- [Códigos de erro e de lint](../reference/codes.md): os grupos, os códigos e os níveis deles.
- [Luna.toml](../reference/toml.md): a tabela `[lint]`.
- [Formatar código](format.md): a disposição do código, que o linter também verifica.
