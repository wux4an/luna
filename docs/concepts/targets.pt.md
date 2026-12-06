---
title: Alvos
order: 80
---

# Alvos

Um alvo é o sistema e a CPU em que um binário roda. Você o indica com `-t`, na forma `os/arch`: `linux/amd64`, `linux/arm64` ou `linux/rv64`. O luna traduz cada nome para o triple que o seu compilador usa. `amd64` significa `x86_64`, `arm64` significa `aarch64` e `rv64` significa `riscv64`. Um nome sem o sistema operacional, como `-t arm64`, significa Linux.

| Alvo | Triple | CPU |
|---|---|---|
| `linux/amd64` | `x86_64-linux-musl` | Intel e AMD de 64 bits |
| `linux/arm64` | `aarch64-linux-musl` | ARM de 64 bits |
| `linux/rv64` | `riscv64-linux-musl` | RISC-V de 64 bits |

Windows, macOS e WebAssembly estão planejados. Indicar um deles agora falha com um erro. Para macOS, o erro é `E0403: macos/arm64: operating system not supported yet`.

## Binários Linux estáticos

Cada alvo Linux usa o musl, uma pequena biblioteca C, e cada binário é estático. Um binário leva a sua própria biblioteca C, então não precisa de `libc.so` nem de um carregador dinâmico na máquina onde roda. A alternativa, ligar à biblioteca C do sistema, funciona apenas em máquinas com uma versão compatível. O luna escolheu binários estáticos para que um binário compilado uma vez rode em qualquer máquina Linux da mesma CPU.

## Um bundle por alvo

Um alvo precisa do seu bundle: a biblioteca C, os cabeçalhos e as bibliotecas de runtime para aquela CPU. O bundle de `x86_64` vem com a compilação padrão. Para os outros, compile o bundle uma vez. [Instale o luna](../start/install.md) lista os comandos.

O luna aceita apenas alvos de 64 bits com ordem de bytes little-endian. O bytecode do Lua 5.1 depende do tamanho dos seus números e da ordem dos bytes, então os três alvos Linux são os que combinam.

## Binários reprodutíveis

O luna gera os mesmos bytes para as mesmas fontes. Os nomes de arquivo dentro de um binário são relativos à raiz do projeto, e nenhum carimbo de data ou caminho de compilação entra nele. Compile uma cópia de um projeto em outro diretório e compare os dois binários:

```sh
cp -r hello ../hello-copy
(cd ../hello-copy && luna build)
cmp dist/hello ../hello-copy/dist/hello && echo "the same bytes"
```

```text
the same bytes
```

Binários reprodutíveis permitem verificar o que você envia. Compile o projeto por conta própria e compare os bytes com o arquivo que você recebeu.

## Vários alvos de uma vez

Passe `-t` mais de uma vez para compilar para vários alvos em um só comando. Cada binário recebe o nome do seu alvo:

```sh
luna build -t linux/amd64 -t linux/arm64
```

```text
☾ luna build  hello 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built hello 0.1.0 in 0.7 s
  dist/hello-linux-amd64   266 KB
  dist/hello-linux-arm64   270 KB
```

Com `-o`, você pode indicar apenas um alvo, porque um arquivo não pode conter vários programas. O comando então para com um erro. [Seu primeiro projeto](../start/project.md) compila um alvo por vez.

## Os tamanhos variam conforme a CPU

O mesmo projeto pequeno gera tamanhos diferentes para cada alvo. Medido aqui com o modo padrão `-O speed`, o projeto de [Seu primeiro projeto](../start/project.md) gera 266 KB para `linux/amd64`, 270 KB para `linux/arm64` e 221 KB para `linux/rv64`. Os modos `-O` mudam o tamanho em todos os alvos, como mostra [Executar e compilar](runtime.md).

Veja também: [Instale o luna](../start/install.md), para os bundles de alvo, e a [referência de alvos](../reference/targets.md), para a tabela dos modos `-O`.
