---
title: Configure um projeto
order: 70
---

# Configure um projeto

Um projeto guarda as suas configurações em `Luna.toml`, na raiz dele. O luna lê o arquivo em cada comando do projeto. Este guia mostra como definir a entrada, a saída e os alvos, e onde estão descritas as outras configurações.

## Defina a entrada e a saída

`[build]` define o programa que `luna build` e `luna run` usam. A `entry` é o script, e a `output` é o diretório dos binários:

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

Com este arquivo, `luna run` executa `src/app.lua`, e `luna build` grava `out/greeter`. Os caminhos são relativos ao projeto, e não podem sair dele.

## Compile para vários alvos

`targets` lista os alvos para os quais `luna build` compila. Cada alvo gera um binário, com o nome do pacote, do sistema operacional e da CPU:

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Executar `luna build` neste projeto grava dois binários em `dist`:

```text
☾ luna build  greeter 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built greeter 0.1.0 in 0.8 s
  dist/greeter-linux-amd64   266 KB
  dist/greeter-linux-arm64   270 KB
```

As flags de `luna build` substituem estas configurações. Por exemplo, `luna build -t linux/rv64` compila para um só alvo. Veja [Compile para outra CPU](cross.md).

## Escolha a otimização

`optimize` aceita `speed` (o padrão), `size` ou `debug`:

```toml
[build]
optimize = "size"
```

Veja [Deixe um binário menor](size.md) para o efeito de cada valor.

## Defina os testes

`[test]` define onde `luna test` procura os arquivos, quanto tempo cada arquivo pode rodar e quantos rodam ao mesmo tempo:

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

Veja [Organize e filtre testes](tests.md).

## Defina o lint, o formato e a documentação

`[lint]` define os níveis dos lints. `[fmt]` define o estilo do `luna fmt`. `[doc]` define o site que `luna doc` gera. Cada um tem o seu próprio guia: [Configure o linter](lint.md), [Formate código](format.md) e [Documente o seu código](document.md).

## Verifique o arquivo

O luna rejeita um arquivo com uma chave desconhecida ou um valor errado antes de qualquer comando rodar. A mensagem indica a chave e o seu código. Por exemplo, uma chave com erro de digitação gera `E0602`. Veja [Solução de problemas](../help/troubleshooting.md) e [Luna.toml](../reference/toml.md) para cada tabela e chave.

## Veja também

- [Luna.toml](../reference/toml.md): cada tabela e chave, com o seu tipo e o seu padrão.
- [O comando luna](../reference/cli.md): as flags que substituem estas configurações.
