---
title: Instale o luna
order: 10
---

# Instale o luna

Ao terminar, você terá um executável `luna`, e `luna --version` imprime a versão dele. A primeira versão publicada é a **Alba** (0.1.0). O luna roda em Linux (amd64, arm64 e riscv64); ele compila programas para mais sistemas, como diz [Targets](#targets).

Você pode baixar uma versão publicada ou compilar o luna a partir do código-fonte.

## Baixe uma versão publicada

1. Baixe o tarball da sua arquitetura e o arquivo com as somas de verificação. Use `linux-arm64` ou `linux-rv64` no lugar de `linux-amd64` nessas máquinas.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Confira o tarball com as somas de verificação. O comando imprime `OK` para ele.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Descompacte-o e coloque o diretório no seu `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Confira a versão.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

O diretório contém `luna` e o seu `lib/`. O luna encontra seus arquivos em um diretório `lib/luna/`, ao lado do executável e nos três diretórios acima dele, então mantenha `lib/` ao lado de `luna` e não mova o executável sozinho. Um link simbólico para `luna` funciona, porque o luna encontra o diretório do programa que realmente executa:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

O luna é um programa estático. Ele não precisa de mais nada na sua máquina e não usa nenhum compilador do seu sistema.

## Compile a partir do código-fonte

Você precisa de um programa: o **xmake**, a ferramenta de compilação. Instale-o em [xmake.io](https://xmake.io).

1. Clone o repositório e entre nele.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compile o luna.

   ```sh
   xmake
   ```

   A primeira compilação demora bastante. Ela baixa a semente, que é a versão Alba, e a confere com a soma fixada em `scripts/seed.lock`. Depois a semente compila o backend do luna, que é LLVM, Clang e LLD, a partir dos pacotes do Alpine e do código-fonte do LLVM, e compila o luna com ele. As compilações seguintes reaproveitam esse trabalho.

3. Confira a versão.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

O `xmake` escreve o executável em `./luna`, na raiz do repositório. O executável tem cerca de 257 MiB, porque o compilador está dentro dele.

O Docker não é necessário. É mais uma forma de compilar o luna, do zero e sem nenhum luna anterior: `xmake f --gen0=docker`. É assim que o projeto verifica que a semente é honesta.

## Targets

`luna build` cria executáveis estáticos para estes targets com o mesmo `luna`, a partir de qualquer um deles:

- Linux: `linux/amd64`, `linux/arm64` e `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` e `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Os bundles com a biblioteca C, seus cabeçalhos e as bibliotecas de runtime de cada target vêm com a versão publicada e com uma compilação a partir do código-fonte. Você não instala nada para um target.

## Execute os testes (opcional)

`xmake smoke` executa todos os testes. Os testes rodam com um ambiente vazio, então mostram que o luna não precisa de nada do seu sistema. A execução demora um pouco.

Próximo: [Seu primeiro programa](hello.md).
