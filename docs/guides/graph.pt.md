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

Cada módulo fica sob o primeiro módulo que o requereu, na ordem dos `require`. `↑` marca um módulo que já aparece acima, `↺` um require que fecha um ciclo (os ciclos são listados com o caminho completo no fim) e `◆` um módulo com código nativo. Os módulos de uma biblioteca mostram o pacote entre colchetes. Acrescente `--std` para expandir `@std`: seus módulos, suas partes internas e seus núcleos nativos. `--depth 2` corta a árvore em dois níveis.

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

Uma imagem precisa de `-o arquivo` ou de um pipe: `luna graph --format svg -o modules.svg`. O SVG não tem scripts, segue o tema claro e escuro, e cada módulo é um grupo com um título que mostra seu caminho e tamanho ao passar o mouse.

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

`--sizes` acrescenta duas colunas: o que cada módulo acrescenta a um binário e o que remover pouparia, contando só o que mais nada requer. Os módulos Lua pesam seu bytecode e os módulos nativos de `@std` seu objeto compilado para o alvo. Escolha-os com `-t` e `-O` como no `luna build`.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B
│   ├── util                                                                    220 B
│   └── @std.tablex                                                           27.5 KB
└── @std.int64 ◆                                                              41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Ver os pacotes

`luna graph --deps` mostra os pacotes do `Luna.lock`, cada um com sua versão fixada e os módulos que fornece, sob os pacotes que o requerem.

## No site de documentação

`luna doc` acrescenta uma página «Grafo de módulos» ao site de um projeto com entrada: o SVG e a árvore como texto, com cada nome ligado à página do seu módulo.
