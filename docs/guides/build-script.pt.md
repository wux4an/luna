---
title: Execute código antes da compilação
order: 120
---

# Execute código antes da compilação

Um projeto pode ter um `build.lua` na raiz. `luna build` o executa antes de compilar o programa, como o Cargo executa `build.rs`. O script gera módulos e arquivos Lua, compila C com o compilador do próprio luna, baixa fontes, executa ferramentas e diz o que linkar. Depois a compilação segue com o que o script fez.

O script usa [`@std.build`], que existe só em `build.lua`. Os exemplos abaixo aparecem como são escritos nesse arquivo, então seus blocos não rodam nos testes.

## Quando o script roda

`luna build`, `luna run` e `luna test` executam `build.lua` primeiro, no modo projeto. `luna run app.lua` e `luna build app.lua` nunca o executam, e `luna lint`, `luna doc` e `luna lsp` leem o que a última execução gerou.

`luna build` executa o script uma vez para cada alvo. `luna run` e `luna test` o executam para esta máquina, no modo `debug`.

O script roda de novo só quando algo que ele leu mudou: um arquivo que ele leu, os arquivos que uma fonte C inclui, uma variável de ambiente, uma permissão dada ou recusada, o próprio `build.lua`, o luna, o alvo, o modo, `SOURCE_DATE_EPOCH` ou `[build]`. Senão, o luna reaproveita os resultados. Um arquivo que só uma ferramenta lê, como um schema, precisa de `build.input("schema.sql")`.

Para usar outro arquivo, ou nenhum, defina `script` em `Luna.toml`:

```toml
[build]
script = "tools/build.lua"
```

`script = false` não executa script nenhum.

## Gere um módulo e um arquivo

`build.module` adiciona um módulo Lua ao programa. `build.file` adiciona um arquivo que [`embed.file`] lê como `@build/<caminho>`:

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

O programa chama `require("version")` e `embed.file("@build/banner.txt")`. Eles funcionam igual em `luna run`, `luna test` e num binário compilado. O módulo não pode ter o nome de um módulo das suas fontes: isso é o erro `E1104`.

`build.target` é para o que o programa serve, e `build.host` é a máquina que executa a compilação. Para dar forma ao programa, use `build.target`.

## Compile C num módulo nativo

`build.cc` compila C e C++ com o compilador do luna, para o alvo ou, com `host = true`, para esta máquina. `build.native` linka os objetos no programa como um módulo:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

O arquivo C exporta `luaopen_fast`, e o programa chama `require("fast")`. Um programa que não requer o módulo não o contém. Os objetos são guardados conforme o que o compilador lê, então uma segunda execução não compila nada.

O compilador segue as regras do script. Ele escreve só no cache do luna, e um arquivo que ele lê (um cabeçalho, um arquivo de `#embed`, uma fonte) fora do projeto precisa de `read:<caminho>` (`E1102`). `flags` aceita só flags que não podem nomear um arquivo: avisos (`-W<nome>`), otimização (`-O`), opções de geração de código de `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` e `-std`. Qualquer outra flag (`-o`, `-MF`, `-include`, `-I`, `@arquivo`, `-fproc-stat-report=…`) é recusado (`E1103`): use `includes`, `defines` e `std`. Uma fonte pode perguntar com `__has_include` se existe um arquivo fora do projeto; ela não descobre mais nada. Uma fonte é C ou C++ (`.c`, `.cc`, `.cpp`, `.cxx`): os arquivos de assembly, e o assembly inline com `.incbin`, `.include`, `.macro` ou `.rept` (o assembler lê arquivos que a lista de dependências não mostra), são recusados (`E1103`).

O luna é um binário estático e não carrega objetos compartilhados, então um módulo nativo é linkado num programa. `luna build` o linka. `luna run` compila o projeto para esta máquina no modo `debug` e executa esse programa. `luna test` faz o mesmo com cada arquivo de teste que requer um módulo nativo (diretamente ou por um módulo de `src/`): compila esse arquivo num programa para esta máquina no modo `debug` e o executa com o mesmo relatório, filtro, timeout e snapshots. Os arquivos que não requerem nenhum rodam dentro do luna como sempre. Só os benchmarks (`--bench`) e os doctests não podem carregar um módulo nativo (`E1108`). Os `require` de um arquivo de teste são procurados quando o programa é construído, como o `luna build` os procura: um nome escrito como string. Um `package.path` que o arquivo muda, ou um nome que ele calcula, não é seguido. Esses programas são ligados um de cada vez, mesmo com `-j`.

## Execute ferramentas e baixe fontes

`build.run` executa o próprio luna, um programa que o script compilou, ou um programa do host. Cada um precisa da permissão `run`, abaixo. Não usa shell. `build.executable` linka uma ferramenta, e `inputs` nomeia os arquivos que só a ferramenta lê:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` baixa um arquivo uma vez. Você informa o SHA-256 do arquivo, e o luna o confere antes de qualquer coisa usar os bytes. Um arquivo com outro hash interrompe a compilação (`E1109`). O arquivo é guardado pelo hash, então uma segunda compilação não o baixa de novo. Um script lê só o que baixou, não o que outros projetos baixaram:

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Dê permissões

O script roda num sandbox. O código dele lê os arquivos do projeto e os da instalação do luna que um compilador lê (seus cabeçalhos e os do runtime), e escreve só em `build.out`; o luna escreve o que o script pede (`build.module`, `build.file`, `build.install`) e a cópia do editor, nunca através de um link. Todo o resto é uma permissão, como no Deno:

| Permissão | Permite | Flag |
|---|---|---|
| `net` | `build.fetch` de uma URL `http` ou `https` | `--allow-net` |
| `run:<nome>` | `build.run` do luna (`run:luna`), de um programa que o script compilou (`run:<seu nome>`) ou de um programa do host | `--allow-run=<nome>` |
| `env:<NOME>` | `build.env("NOME")` | `--allow-env=<NOME>` |
| `read:<caminho>` | ler sob esse diretório | `--allow-read=<caminho>` |

As flags `--allow-run`, `--allow-env` e `--allow-read` recebem uma lista separada por vírgulas, e permitem tudo do seu tipo quando não têm valor. `-A` permite tudo. Coloque em `Luna.toml` as permissões que um projeto sempre precisa:

```toml
[build]
allow = ["net", "run:docker"]
```

Quando o script precisa de uma permissão que você não deu e o luna roda num terminal, o luna pergunta. `y` permite esse acesso para este comando, `n` o recusa, e `A` permite todos os acessos desse tipo para este comando. Nada é lembrado. Sem terminal, ou com `--no-prompt`, o acesso é recusado, e a mensagem nomeia a flag e a entrada de `allow` que o concedem (`E1102`).

O sandbox confina o próprio script Lua: ele lê os arquivos do projeto e os da instalação do luna que um compilador lê (seus cabeçalhos e os do runtime), e escrever fora de `build.out` é recusado (`E1103`). Um programa que você permite executar, o luna e os programas que o script compilou incluídos, roda com os seus direitos, fora do sandbox: com `run:luna` o script pode executar qualquer comando do luna, como `luna cc -o /qualquer/lugar`. Compilar com `build.cc` não precisa de permissão, e o compilador segue as regras do script.

`allow` no `Luna.toml` de um projeto que você clona dá essas permissões sem perguntar. Leia `[build]` e `build.lua` antes de executar um projeto que não é seu.

## Compile sem programa Lua

Um projeto pode ser só o seu script de compilação. Defina `entry = false`, e `luna build` executa o script e instala o que ele fez em `dist/`, ou no diretório de `-o`:

```toml
[build]
entry = false
```

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/tool.c" } })
local tool = build.executable({ name = "tool", objects = objects })
build.install(tool, "bin/tool")
```

`luna run` não tem programa para executar num projeto assim (`E1110`). `build.install` e o próprio binário não escrevem através de um link: um `dist` que é um link, ou um diretório do destino que é um, é recusado (`E1112`).

## Diga o que você fez

`build.summary` diz ao luna o que o script fez. O luna o escreve como a última linha da compilação, no seu estilo e no seu idioma:

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` é obrigatório. `count` (um número inteiro), `unit`, `into` e `link` são texto opcional. `message` substitui a frase do luna, e os campos preenchem as suas `{chaves}`:

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

As cores chegam a um terminal e são retiradas em um pipe ou com `NO_COLOR`. O script não pode perguntar ao terminal a sua profundidade, então dê uma a `color.paint`. Qualquer outro caractere de controle é retirado. `build.summary` são dados e não precisa de permissão. Chame-o uma vez: uma segunda chamada, um campo que não existe ou um tipo errado é um erro. Sem ele, uma compilação sem programa Lua diz quantos arquivos instalou.

## Use os módulos gerados no editor

A última execução também copia os módulos e arquivos para `.luna/build/` no projeto. `luna lint`, `luna doc` e `luna lsp` os leem ali, então `require("version")` tem seus tipos sem executar o script. `luna init` adiciona `.luna/` ao `.gitignore`. O editor oferece `@std.build` só no script de compilação. Com vários alvos, guarda os módulos do último. Não é escrita através de um link: se `.luna` é um link, o luna avisa (`W1102`) e o deixa como está.

## Mantenha a compilação reproduzível

As mesmas fontes dão o mesmo binário, de qualquer diretório. Os módulos gerados se chamam `@build/<nome>.lua`, e os objetos são compilados com os prefix maps do luna. O script não pode ler o relógio nem os números aleatórios: `os.time()` é `SOURCE_DATE_EPOCH`, ou 0, e os números aleatórios são fixos. As fontes C veem o mesmo: `__DATE__`, `__TIME__` e `__TIMESTAMP__` são essa data. `tostring` de uma tabela ou função mostra um número, não um endereço; a ordem de `pairs` sobre chaves que não são strings não é fixa, então não deixe que ela decida o que o script gera. `SOURCE_DATE_EPOCH` é um número inteiro de segundos em dígitos; qualquer outra coisa é `E1113`.

## O que pode dar errado

- O script parou com um erro: a mensagem tem a linha de `build.lua` (`E1101`).
- Um passo de C falhou: as mensagens do compilador vêm primeiro (`E1106`).
- `@std.build` foi requerido fora do script de compilação (`E1111`).

## Veja também

- [Compilar C com o luna cc](native.md): use o compilador à mão.
- [Inclua arquivos dentro do binário](embed.md): leia os arquivos que o script gera.
- [Configure um projeto](config.md): a tabela `[build]`.
