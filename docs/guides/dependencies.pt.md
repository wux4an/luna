---
title: Usar bibliotecas de outros
order: 85
---

# Usar bibliotecas de outros

Um projeto pode usar uma biblioteca Lua de um repositório git. `luna add` a nomeia uma vez, `Luna.lock` a fixa em bytes exatos, e `luna run`, `luna test`, `luna build`, `luna lint` e `luna lsp` encontram seus módulos como se fossem seus. O luna não precisa do programa git: baixa por HTTPS e compila C com o próprio compilador. Este guia mostra como adicionar, atualizar e remover uma dependência.

## Adicionar uma dependência

Nomeie um repositório git como no Go, sem esquema:

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

O luna escreve o requisito na tabela `[dependencies]` do `Luna.toml`, fixa os arquivos exatos no `Luna.lock` (faça commit dos dois) e guarda uma cópia dos módulos em `.luna/deps/`, que o editor lê. Depois `require("json")` funciona.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Um requisito git `v0.1.2` aceita tags novas compatíveis (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` fixa um commit.

## Mudar uma versão

`luna add nome@versão` define um requisito, `@commit` fixa um commit e `@latest` atualiza. Nada mais se move se você não pedir: uma versão do `Luna.lock` que ainda cumpre todos os requisitos é mantida.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Manter os arquivos fiéis ao código

`luna tidy` lê os módulos que seu código requer. Adiciona as dependências do `Luna.toml` que faltam no `Luna.lock`, remove as que nada requer, baixa os arquivos que faltam e confere cada árvore fixada com seu hash. `luna tidy --check` não muda nada e sai com 1 se algo mudaria, útil em CI.

```sh
luna tidy
luna tidy --check
```

Um módulo que nenhuma dependência dá é o erro `E1202`, e o luna nunca adivinha de onde vem: indique a fonte com `luna add`.

## C em uma dependência

Uma dependência pode trazer código C com seu `build.lua`. O luna executa esse script no sandbox de build quando seu projeto compila, executa ou testa, compila o C com o próprio compilador para cada target e liga o módulo só nos programas que o requerem. O que o script pede (baixar com `build.fetch`, executar um programa) precisa da sua permissão, pedida em nome da dependência; `--allow-run=<programa>` ou `-A` em `luna build`, `luna run` e `luna test` a concede. Veja [Execute código antes da compilação](build-script.md).

## Offline e seguro

`--offline`, ou `LUNA_OFFLINE=1`, nunca toca a rede: um arquivo que não está no cache do luna é o erro `E1207`. Os downloads usam só HTTPS, e um host que serve outros bytes que os fixados no lock é o erro `E1203`, nunca uma atualização.

O cache é privado do seu usuário: o luna confia na chave `deps.key` e nas árvores que ele guarda, então elas devem ser suas (uma chave com permissões de grupo ou outros, um link ou um diretório onde qualquer um escreve é o erro `E1215`). Um cache restaurado de um job em que você não confia e compartilhado com seus builds é uma decisão de confiar nele.

## Veja também

- [Configurar um projeto](config.md): as outras configurações do `Luna.toml`.
- [O comando luna](../reference/cli.md): `luna add` e `luna tidy`.
- [Luna.toml](../reference/toml.md): a tabela `[dependencies]`.
