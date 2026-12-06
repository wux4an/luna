---
title: Instale o luna
order: 10
---

# Instale o luna

Ao final, você tem um executável `luna`, e `luna --version` mostra a sua versão. O luna ainda não tem uma versão de lançamento, então você o compila a partir do código-fonte em x86_64 Linux.

Você precisa de dois programas na sua máquina:

- **xmake**, a ferramenta de build. Instale-a em [xmake.io](https://xmake.io).
- **Docker**. O build roda um contêiner Alpine Linux que compila o compilador do luna.

Você não precisa de mais nada. O build não usa um compilador do seu sistema.

1. Clone o repositório e entre nele.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compile o luna.

   ```sh
   xmake
   ```

   O primeiro build demora muito, porque compila o LLVM e o Clang dentro do contêiner. Os builds seguintes reaproveitam esse trabalho.

3. Confira a versão.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

## Onde fica o executável

O `xmake` grava o executável em `./luna`, na raiz do repositório. O executável tem cerca de 257 MiB, porque o compilador está dentro dele.

O luna encontra os seus arquivos em um diretório `lib/luna/`. Ele procura ao lado do executável e nos três diretórios acima dele. Mantenha `lib/` ao lado de `luna`, e não mova o executável sozinho.

Para rodar `luna` de qualquer lugar, crie um link para ele em um diretório do seu `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

Um link simbólico funciona, porque o luna encontra o diretório do programa que realmente roda.

## Alvos

A compilação padrão inclui apenas o bundle para x86_64 Linux. Para gerar programas para outro alvo Linux, compile também o bundle dele:

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Cada bundle traz a biblioteca C, os seus cabeçalhos e as bibliotecas de runtime de um alvo. Você precisa do bundle antes de gerar para o alvo dele.

## Rode os testes (opcional)

`xmake smoke` roda todos os testes. Os testes rodam com um ambiente vazio, então mostram que o luna não precisa de nada do seu sistema. A execução demora um pouco.

Próximo: [Seu primeiro programa](hello.md).
