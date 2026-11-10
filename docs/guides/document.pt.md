---
title: Documente o seu código
order: 60
---

# Documente o seu código

`luna doc` gera um site de documentação a partir dos comentários do seu código Lua. Um comentário acima de uma função documenta essa função, e cada exemplo em um comentário roda como teste. Este guia mostra como escrever os comentários, verificar os exemplos e publicar o site.

## Escreva um comentário de documentação

Um comentário de documentação começa com `---` e fica logo acima da função ou da tabela que descreve. A sua primeira frase é o resumo que aparece nas listas. As linhas `---@param` e `---@return` informam os tipos dos valores. Um exemplo é um bloco `lua` dentro do comentário:

```lua no-run
local greet = {}

--- Uma saudação para `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

O exemplo no comentário é um teste. Ele mostra o valor que a função retorna, e `luna test` verifica esse valor.

## Leia um nome no terminal

Dê a `luna doc` um nome para imprimir a sua documentação no terminal. Para `greet.hello`, ele imprime a assinatura da função, o seu resumo, e os seus parâmetros e valores de retorno:

```sh
luna doc greet.hello
```

Um nome é procurado nos módulos do projeto e, depois, em `@std`. Os nomes de `@std` são escritos com o prefixo, como no código: `luna doc @std.fs.read`. Um nome precisa de um projeto, um `Luna.toml` no diretório ou acima dele. Fora de um projeto, `luna doc greet.hello` para na hora com o erro `E0715`. Os nomes de `@std` funcionam em qualquer lugar.

## Documente arquivos

Dê a `luna doc` o caminho de um ou mais arquivos Lua para documentar esses arquivos, em um projeto ou fora dele:

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

O terminal mostra cada módulo dos arquivos, com cada item por completo. Um argumento é um arquivo quando existe, ou quando termina em `.lua`. Um arquivo `.lua` que não existe gera o erro `E0716`. Arquivos e um nome juntos geram o erro `E0717`.

As outras flags também funcionam com os arquivos. `-o dir` e `--serve` geram um site só com esses arquivos. `--check` executa os seus exemplos e verifica a documentação. `--coverage` e `--format` usam apenas esses arquivos.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Leia a documentação do luna e de @std

`luna doc @std` lista os módulos da biblioteca padrão no terminal, cada um com o seu resumo, e `luna doc @std.fs.read` mostra um nome. Os dois funcionam em qualquer lugar. `@std` nunca gera um site: `-o` e `--serve` com ele param com o erro `E0718`. `--format md|json`, `--check` e `--coverage` funcionam com `@std`; `--format` escreve na saída padrão.

Para ler toda a documentação do luna, os seus guias e a referência de `@std`, como um site, execute:

```sh
luna --tour
```

Ele serve o site que a compilação do luna instalou ao lado do binário, em `localhost`, a partir da porta 4242 (ou da próxima livre), até você pressionar Ctrl-C.

O site de um projeto liga os nomes de `@std` apenas quando `[doc] std_url` indica onde fica a sua referência; sem isso, eles são código comum.

## Verifique os exemplos

`luna doc --check` executa os exemplos da documentação, como `luna test` faz. Ele não grava nada. Um exemplo que falha é um erro, com o código `L8002`:

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Encontre os nomes sem documentação

`luna doc --coverage` mostra a parte de cada módulo que tem documentação e exemplos:

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

Os lints de `doc` também verificam os comentários. Por exemplo, `broken-doc-link` aponta um link para um nome que não existe. Veja [Códigos de erro e de lint](../reference/codes.md).

## Gere o site

Execute `luna doc` sem um nome. Ele grava o site em `dist/doc`, que é a `output` de `[doc]`:

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Abra `dist/doc/index.html` em um navegador. O site é um diretório de arquivos estáticos. Copie o diretório para qualquer servidor web para publicá-lo.

Para ver as mudanças enquanto edita, execute `luna doc --serve`. Ele serve o site em `localhost`, gera-o de novo a cada alteração e recarrega o navegador.

## Acrescente guias

Cada arquivo Markdown em `docs` é uma página do site. Um guia começa com um front matter que informa o seu título e a sua posição na barra lateral:

```md
---
title: Your first project
order: 30
---
```

O diretório `docs` é o padrão. Defina `guides` em `[doc]` para usar outro diretório. Para ligar a um item do código, coloque o nome dele entre colchetes e em fonte de código, como em ``[`greet.hello`]``.

## Traduza os guias

Escreva uma tradução como um arquivo Markdown ao lado do original. Acrescente o idioma ao nome, antes de `.md`: `docs/start/hello.md` em espanhol é `docs/start/hello.es.md`, e a página inicial `docs/index.md` é `docs/index.es.md`. Nada precisa ser configurado.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

Os idiomas são os valores que `language` aceita em `[doc]`: `en`, `es`, `pt`, `fr`, `it`, `ro` e `ca`. Um nome como `v1.2.md` é um guia comum, porque `2` não é um idioma.

`luna doc` gera o site uma vez para cada idioma que encontra. O idioma dos guias (`language`, `en` por padrão) fica na raiz do site. Cada outro idioma fica em um diretório próprio: `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. Em cada idioma:

- O texto do site (Search, Parameters, Returns) está nesse idioma.
- Um guia é a sua tradução, quando existe. Caso contrário, é o original, com uma nota que diz que ainda não foi traduzido.
- As páginas de módulos e tipos são as mesmas. Os comentários de documentação não são traduzidos.
- Cada guia tem o título e o `order` do seu próprio front matter.
- Um link para outro guia, como `[next](next.md)`, leva à página do mesmo idioma.
- A busca, o índice e as cópias em Markdown são os desse idioma.

Quando o site tem mais de um idioma, a barra superior tem um menu para trocar o idioma. Cada item é um link para a mesma página.

Uma tradução é um guia, e o seu código pode ser diferente do original. `luna test` e `luna doc --check` executam os seus exemplos como testes próprios, e verificam os seus blocos `no-run`.

Uma tradução precisa do seu original. Se `docs/start/hello.md` não existir, `docs/start/hello.es.md` é um erro, `E0714`, que nomeia o arquivo. Uma tradução para o idioma dos guias também é um erro.

## Defina as configurações do site

A tabela `[doc]` de `Luna.toml` define o título, o logo, a cor de destaque e os links para os arquivos de código. Veja [Luna.toml](../reference/toml.md).

## Mude as cores

Defina as cores do site em `[doc.theme]`, e as cores do seu tema escuro em `[doc.theme.dark]`. Cada nome é opcional:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Gere o site de novo para vê-las. Cada nome que o tema aceita está em [`[doc.theme]`](../reference/toml.md#doctheme).

## O que pode dar errado

- Um exemplo que falha interrompe `luna doc --check` com o código de saída `1`. Leia a mensagem: ela nomeia a linha do comentário.
- Uma tradução sem o seu original interrompe `luna doc`, `luna doc --check` e `luna test` com `E0714`. Escreva o original, ou renomeie o arquivo.
- Um nome privado, como `_helper` ou um marcado com `---@private`, fica de fora do site. Use `--private` para incluí-lo.

## Veja também

- [Organize e filtre testes](tests.md): os testes que `luna test` executa, com os exemplos.
- [Configure um projeto](config.md): as configurações `[doc]` em `Luna.toml`.
