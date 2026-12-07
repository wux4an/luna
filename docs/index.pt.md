---
title: luna
order: 0
---

# luna

Luna é um runtime e toolchain de Lua 5.1 em um único executável estático. `luna run` executa um script Lua. `luna build` transforma o mesmo script em um binário independente, sem runtime nem biblioteca compartilhada para instalar.

```lua no-run
local server = require("@std.http.server")

local app = server.app()
app:get("/", function(c) return c:text("Hello from one file") end)
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
assert(app:listen(":8080"))
```

Compile o script em um único arquivo e execute esse arquivo em qualquer máquina Linux x86_64:

```sh
luna build hello.lua -o hello
./hello
```

Peça uma saudação ao servidor em outro terminal:

```sh
curl localhost:8080/hello/Ada
```

```text
{"hello":"Ada"}
```

O binário contém a VM do Lua e apenas os módulos padrão que o programa usa. O executável `luna` também contém um compilador de C e C++, então `luna cc` e `luna c++` compilam esses programas também.

## Quatro caminhos para começar

- **Primeira vez com Lua?** Leia [Comece aqui](start/index.md) e depois [Um tour pelo Lua](tour/index.md).
- **Já conhece Lua?** Leia [Conceitos](concepts/index.md) e depois [Construa um programa real](projects/index.md).
- **Precisa de uma resposta agora?** Consulte os [guias práticos](guides/index.md), o [livro de receitas](cookbook/index.md) ou a [biblioteca padrão](std/index.md).
- **Avaliando o luna?** Leia [luna e outras ferramentas](help/compare.md). Ele diz quando o luna é a escolha errada.

## Status

O luna está em pré-alpha. Os recursos listados como prontos funcionam e têm testes, mas espere mudanças incompatíveis. A primeira versão publicada é a Alba (0.1.0): [baixe-a ou compile o luna a partir do código-fonte](start/install.md).

O luna roda em Linux x86_64. Ele gera programas para `linux/amd64`, `linux/arm64` e `linux/rv64`. Ele também gera programas para Windows (`windows/amd64`) e macOS (`macos/arm64`, `macos/amd64`), com menos módulos `@std` por enquanto (veja [Alvos](reference/targets.md)). WebAssembly está planejado.

## Para agentes de IA

[`llms.txt`](llms.txt) lista todas as páginas deste site em Markdown. [`llms-full.txt`](llms-full.txt) reúne toda a referência da API em um único arquivo.
