---
title: Experimentar código no REPL
order: 5
---

# Experimentar código no REPL

O REPL é onde você digita Lua e vê os resultados na hora. Use-o para testar uma ideia, explorar uma função de [`@std.fs`] ou carregar os módulos do seu projeto e chamá-los. `luna -e` e `luna -` executam código que não está em um arquivo.

## Iniciar

Execute `luna repl`. Executar `luna` sozinho, em um terminal, é o mesmo.

```sh
luna repl
```

Em um terminal com cores, luna recebe você com uma placa, e a lua do dia está em sua moldura. Um terminal estreito, ou sem cores, recebe uma só linha. `luna repl -q` começa sem boas-vindas e termina sem despedida.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Lê um arquivo inteiro e devolve seu conteúdo como bytes.
```

## Digitar código

- **Uma expressão mostra seu valor.** `x = 1` não imprime nada e `x` imprime `1`. Vários valores são separados por tabulações, como `print` faz.
- **Uma instrução que não terminou continua na linha seguinte.** O prompt `…` é recuado conforme os blocos abertos. Pressione `Alt-Enter` para adicionar uma linha a uma entrada que já está completa. Uma linha vazia após uma entrada aberta a executa, e o erro aparece.
- **Um `local` de nível superior continua vivo.** `local fs = require("@std.fs")` em uma linha, `fs.read` na seguinte. Difere de Lua em um ponto: um nome declarado de novo (`local x = 1`, depois `local x = 2`) é uma só variável, então uma função que usou o primeiro `x` vê o segundo.
- **`_` guarda o último resultado.** `_1`, `_2` e os demais guardam cada um de seus valores.
- **Uma lista de registros é uma tabela** quando cabe no terminal.
- **Um erro é mostrado como luna mostra todos**, com seu código e o traceback só do seu código. A sessão continua.

Ctrl-C limpa a entrada; com a entrada vazia, sai do REPL, como Ctrl-D. Enquanto o código roda, ele o interrompe e imprime `interrupted`; o que rodou antes permanece. Código preso dentro de uma função de C nunca chega a um ponto em que luna possa pará-lo: pressione Ctrl-C duas vezes em um segundo e o REPL termina.

## Teclas

| Tecla | Faz |
|---|---|
| Setas, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | mover por caractere, para o início e o fim da linha, por palavra |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | cortar uma palavra, até o início, até o fim, e colar |
| `Cima`, `Baixo` | percorrer o histórico pelo que você digitou |
| `Ctrl-R` | buscar no histórico |
| `Tab` | completar um nome |
| `Ctrl-L` | limpar a tela |
| `Ctrl-C` | limpa a entrada; com a entrada vazia, sai |
| `Ctrl-D` | sair, com a entrada vazia |

O histórico fica em `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), legível só por você. Uma entrada que começa com um espaço não é guardada.

## Completar nomes

`Tab` completa o que realmente existe: os nomes da sua sessão, os campos de um valor (`string.fo` vira `string.format`) e, dentro de `require("…")`, os módulos de [`@std`] e do seu projeto. luna lê os nomes sem chamar nenhuma função sua.

Um candidato é inserido. Com vários, luna insere o que eles têm em comum e mostra um menu sob a linha. `Tab` e as setas se movem nele, `Enter` pega o nome e `Escape` o fecha. O menu diz o que é o nome selecionado e, quando luna sabe, seu resumo.

Dentro de uma chamada de uma função documentada, uma dica esmaecida após a linha mostra sua assinatura: `fs.read(` mostra `@std.fs.read(path)`. A documentação é construída em segundo plano na primeira vez que é pedida, então o prompt nunca espera.

## Comandos

Uma linha que começa com `:` é um comando do REPL.

| Comando | Faz |
|---|---|
| `:help` | as teclas e os comandos |
| `:doc <nome>` | a documentação de um nome, como `luna doc` a mostra: `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <arquivo>` | executa um arquivo na sessão: seus globais passam a ser da sessão, seus locais continuam seus |
| `:reload [módulo]` | esquece um módulo, ou todos os do projeto que estão carregados, para que o próximo `require` o execute de novo |
| `:reset` | recomeça com uma sessão nova |
| `:clear` | limpa a tela |
| `:quit` | sai |

## Tarefas

Uma tarefa que [`@std.async`] iniciou continua rodando enquanto você digita, e o que ela imprime aparece acima do prompt. Uma expressão cujo valor é uma tarefa é esperada, e seus resultados são impressos:

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Atribua a tarefa para guardá-la sem esperar: `t = async.spawn(…)`.

## Em um projeto

Iniciado dentro de um projeto (um diretório com `Luna.toml`, ou abaixo de um), o REPL encontra os módulos como `luna run` faz: o diretório da entrada, seu `lib/`, as bibliotecas de `Luna.lock` e os módulos que `build.lua` gera. A entrada em si não é executada.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

Depois de mudar um arquivo, `:reload` o executa de novo no próximo `require`. Um projeto que constrói módulos em C com `build.lua` recebe um aviso: luna não carrega objetos compartilhados, então esses módulos não podem ser requeridos no REPL. Execute o código em um programa que os ligue, com `luna run` ou `luna test`.

## Em um pipe

Quando sua entrada não é um terminal, `luna repl` lê uma entrada por vez e escreve os resultados sem cores, sem edição e sem prompt. É assim que scripts e agentes o usam:

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

Termina com status 0, ou 1 se a última entrada falhou.

Uma primeira linha que começa com `#!` é ignorada. Uma expressão cujo valor é uma tarefa é esperada, e uma tarefa que nunca termina deixa a sessão esperando: atribua-a (`t = async.spawn(…)`) para deixá-la correr, ou dê a cada entrada um limite de tempo com `luna repl --timeout 5`. O que uma entrada imprime é escrito antes de ler a seguinte.

## Executar código sem arquivo

`luna -e` executa o código que vem depois dele, como o `-c` do Python. Os argumentos seguintes estão em `arg` e `...`:

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` executa o programa que lê da entrada padrão:

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` faz o mesmo e aceita as flags de `luna run`.

Ambos executam como `luna run` executa um arquivo: os mesmos módulos, os mesmos códigos de saída, e as tarefas de [`@std.async`] são esperadas no fim. Não executam `build.lua`.

## Executar código em uma caixa

O REPL executa seu código em uma caixa de [`@std.sandbox`], e seus programas podem fazer o mesmo. Uma caixa é um estado de Lua próprio, com seus globais, seus módulos e sua memória, e pode ser limitada em tempo e em instruções:

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

Um limite é verificado entre instruções. Uma única chamada longa a uma função de C, como um padrão de Lua que retrocede sem fim, só é alcançada quando retorna.
