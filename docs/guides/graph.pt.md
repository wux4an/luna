---
title: Ver como os módulos se encaixam
order: 25
---

# Ver como os módulos se encaixam

`luna graph` mostra como um programa é feito de módulos: qual módulo depende de qual, o que vem de `@std` e das suas bibliotecas, onde estão os ciclos e o que cada peça acrescenta a um binário. Ele lê os mesmos `require` literais que o `luna build` encontra no bytecode, então nunca executa o seu programa.

## Ler a árvore

Sem argumentos, `luna graph` desenha a entrada do projeto e o que ela requer. Um arquivo também serve: `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Cada módulo fica sob o primeiro módulo que o requereu, na ordem dos `require`. `↑` marca um módulo que já aparece acima, `↺` um require que fecha um ciclo (os ciclos são listados com o caminho completo no fim) e `◆` um módulo com código nativo. Os módulos de uma biblioteca mostram o pacote entre colchetes. Acrescente `--std` para expandir `@std`: seus módulos, suas partes internas e seus núcleos nativos. `--depth 2` mantém o que está a no máximo dois `require` da entrada, contados pelo caminho mais curto (o que a entrada requer diretamente fica sempre em 1); um módulo que perdeu o que requer termina em `…`. As marcas esmaecidas dizem `gerado` para um módulo que o `build.lua` fez e `não baixado` para uma dependência cujos arquivos não estão no disco. A árvore cabe na largura do terminal: um nome longo é cortado com `…` e uma cadeia profunda dobra o recuo em `…(+N)`.

## Escolher um formato

`--format` escolhe como o grafo é escrito:

| Formato | O que você recebe |
|---|---|
| `tree` | a árvore acima, o padrão |
| `grouped` | os módulos do projeto, depois os pacotes e `@std` em blocos, com quem os usa |
| `dot` | DOT do Graphviz, para outras ferramentas |
| `json` | o mesmo grafo com `version`, `nodes`, `edges` (com a linha de cada `require`) e `cycles`, para programas e agentes |
| `svg` | uma imagem que o luna desenha, com `--layout down\|right\|radial` e `--style box\|dot` |
| `treemap` | um SVG cujos retângulos são o que cada módulo acrescenta a um binário |

Uma imagem precisa de `-o arquivo` ou de um pipe: `luna graph --format svg -o modules.svg`. O SVG não tem scripts, segue o tema claro e escuro, e cada módulo é um grupo com um título que mostra seu nome, pacote e caminho ao passar o mouse e, com `--sizes`, seu tamanho e o que remover pouparia.

## Descobrir quem usa um módulo

`--focus` mantém do que um módulo depende e o que o usa:

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## Ver quanto pesa cada módulo

`--sizes` acrescenta duas colunas: o que cada módulo acrescenta a um binário e o que remover pouparia, contando só o que mais nada requer. Os módulos Lua pesam seu bytecode e os módulos nativos de `@std` seu objeto compilado para o alvo. Escolha-os com `-t` e `-O` como no `luna build`; só significam algo com `--sizes` (ou `--format treemap`) e sem ele são um erro de uso.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B       471 B
│   ├── util                                                                    220 B       220 B
│   └── @std.tablex                                                           27.5 KB     27.5 KB
└── @std.int64 ◆                                                              41.3 KB     41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Ver os pacotes

`luna graph --deps` mostra os pacotes do `Luna.lock`, cada um com sua versão fixada e os módulos que fornece, sob os pacotes que o requerem. Um pacote já mostrado leva `↑`, um que volta a um pacote acima `↺` e um que o lock não tem `(fora de Luna.lock)`. Um projeto que declara `[dependencies]` mas não tem `Luna.lock` recebe um erro que aponta para `luna tidy`.

## O que convém saber

- `luna graph` nunca baixa nada. Lê `Luna.lock` e o que há em `.luna/deps`: uma dependência cujos arquivos não estão lá é um nó marcado `não baixado` (`luna tidy` os baixa). Não escreve nada em `.luna/`; só roda o `build.lua` do projeto, como o `luna build`.
- Cada `require` literal é uma aresta, também o que está dentro de uma função, então um `require` preguiçoso (o que evita um ciclo no carregamento, como o de `@std.tty` e `@std.color`) aparece como ciclo.
- Um módulo que não é encontrado, ou um arquivo que não compila, interrompe o grafo com o erro que o `luna build` daria.
- `-o` nunca sobrescreve um módulo do programa.

## No site de documentação

`luna doc` acrescenta uma página «Grafo de módulos» ao site de um projeto com entrada: o SVG e a árvore como texto, com cada nome ligado à página do seu módulo.
