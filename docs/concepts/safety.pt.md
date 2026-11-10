---
title: Padrões seguros
order: 70
---

# Padrões seguros

A biblioteca padrão escolhe o comportamento seguro quando você não diz o contrário. Cada padrão protege contra uma falha comum: perda de dados, memória consumida por entradas hostis ou um programa que espera para sempre. Você pode mudar a maioria deles com uma opção, e cada módulo informa isso na sua página. Uma mudança no código fica visível, então quem lê vê a decisão.

## Recusar uma remoção sem condição

[`@std.sql`] recusa apagar ou atualizar uma tabela inteira por acidente. Uma remoção precisa de uma condição, ou do `all_rows()` explícito para a tabela inteira:

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Gravar arquivos de uma só vez

O `write` de [`@std.fs`] com `atomic = true` grava um arquivo temporário e o renomeia sobre o antigo. Quem lê vê o arquivo antigo ou a substituição completa. Nunca vê a substituição pela metade, mesmo que o programa pare no meio do caminho.

## Limitar o que a descompressão produz

[`@std.compress`] para de descomprimir em 64 MiB, a menos que você passe `max`. Um arquivo comprimido pequeno pode se expandir para gigabytes. O limite impede que um arquivo assim consuma toda a memória.

## Limitar o que uma requisição pode enviar

[`@std.http.server`] lê no máximo 64 KiB de cabeçalhos de requisição, e um corpo de requisição de no máximo 4 MiB. Defina `body_limit` em `server.app` para mudar o limite do corpo.

[`@std.net`] interrompe uma linha com mais de 64 KiB, e retorna o código `too_long` em vez de continuar lendo.

## Parar uma expressão regular que retrocede demais

Com `match_limit` definido, [`@std.regex`] interrompe uma busca que exige trabalho demais, e retorna o código `limit`. Defina-o quando o padrão roda sobre um texto vindo de fora.

## Esperar um banco bloqueado e depois falhar

[`@std.sqlite`] liga as chaves estrangeiras e o write-ahead logging, e espera até 5 segundos por um bloqueio antes de falhar. A opção `untrusted` limita o que o SQL pode fazer. Use-a para SQL ou para um arquivo de banco de dados que vem de outro lugar.

## Verificar certificados por padrão

[`@std.tls`] verifica cada certificado e cada nome contra as raízes confiáveis do sistema. A opção `insecure = true` pula as verificações, e o programa então escreve um aviso no stderr.

## Executar programas sem um shell

[`@std.process`] executa um programa a partir de uma lista de argumentos. Ele nunca passa os argumentos por um shell, então um nome de arquivo com espaço ou ponto e vírgula não consegue executar outro comando. A opção `timeout` interrompe o programa e todos os programas que ele iniciou.

## Manter os arquivos compactados dentro do seu diretório

[`@std.archive`] recusa extrair uma entrada cujo caminho saia do diretório de destino, por meio de `..` ou de um link.

## Por que os padrões protegem

A alternativa é uma API que funciona até a entrada ser incomum, e então falha de um jeito que você não planejou. Os padrões do luna falham cedo e dizem o motivo, com um código que você pode consultar. Você relaxa um padrão escrevendo uma opção, e a opção fica no código para o próximo leitor.

Veja também: [Códigos de erro](errors.md), para os códigos que esses limites retornam, e [A biblioteca padrão](std.md), para a convenção que eles seguem.
