---
title: A biblioteca padrão
order: 40
---

# A biblioteca padrão

`@std` é a biblioteca padrão do luna. Ela tem módulos para arquivos, processos, texto e formatos de dados, tempo, redes, HTTP, bancos de dados, concorrência, criptografia e programas de linha de comando. Você carrega um módulo com `require("@std.json")`. O alias `std.json` carrega a mesma tabela, então os dois nomes funcionam.

Três decisões moldam a biblioteca, e o resto desta página as explica.

## Uma convenção de erro

Uma função que pode falhar por um motivo normal retorna três valores: `nil`, uma mensagem para as pessoas e um código para os programas. O código é uma string curta que nunca muda de significado. O seu programa decide com base no código, e mostra a mensagem para você ou para quem executa o programa:

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

Os códigos que os módulos retornam vêm de uma lista única. Os mais comuns são estes:

| Código | Significado |
|---|---|
| `not_found` | Um arquivo, um diretório, um programa ou um processo não existe. |
| `exists` | O que você pediu para criar já existe. |
| `permission` | O sistema não permite a operação. |
| `invalid` | A entrada está malformada, por exemplo um texto JSON ou uma data. |
| `timeout` | Um limite de tempo foi atingido. |
| `limit` | A entrada ou a saída passou de um limite que a função impõe. |
| `closed` | A entrada terminou antes de a função ter o que precisava. |
| `io` | Qualquer outro erro vindo do sistema. |

Um argumento errado é um bug no seu programa, e não uma condição a tratar. Uma função com um argumento errado, como um número onde deveria haver um caminho, gera um erro na chamada. O erro indica a linha de quem chamou.

Os iteradores seguem a mesma regra. Um iterador que não pode retornar `nil` sem encerrar o seu laço entrega o erro como um item. Cada módulo diz como os seus iteradores informam erros.

## Cada módulo documenta suas funções com exemplos

Cada função de `@std` tem uma entrada de referência com um exemplo, e cada exemplo roda como um teste. Os testes verificam a documentação além do código: quando um exemplo deixa de ser verdadeiro, o seu teste falha. Leia uma entrada no terminal com `luna doc @std.json.decode`.

## Só o que você usa entra em um binário

Um binário contém os módulos padrão que o seu programa requer, e nenhum outro. O luna os lista no relatório de compilação, como mostra [Um comando de tarefas](../projects/todo.md). Um módulo traz consigo os módulos de que depende, então o relatório pode listar mais do que o programa nomeia.

Alguns módulos são mistos: uma API em Lua sobre um núcleo nativo escrito em C. Você vê apenas a API em Lua. O núcleo em C é ligado quando um módulo precisa dele, e é compilado para cada alvo.

## Por que uma convenção

Todo módulo falha do mesmo modo, então você aprende a convenção uma vez. A alternativa é que cada módulo invente os seus próprios erros, com exceções em alguns lugares e `nil` em outros. Aí você precisa ler o código-fonte de cada módulo para saber o que pode acontecer. Com uma convenção única, `assert` transforma qualquer falha em erro quando você não quer tratá-la, como mostra [Erros](../tour/errors.md).

Veja também: [Códigos de erro](errors.md), para os códigos que o luna imprime, e a [biblioteca padrão](../std/index.md), para cada módulo.
