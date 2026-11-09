---
title: Um compilador de C por dentro
order: 30
---

# Um compilador de C por dentro

`luna cc` é um compilador de C completo, e `luna c++` é um compilador de C++ completo. Os dois são o Clang. O linker é o LLD. Os dois estão dentro do executável `luna`, então rodam com um ambiente vazio e não precisam de `PATH`:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

As versões são as com que o luna foi construído:

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

A linha do Clang diz `Alpine` porque o compilador é construído a partir das fontes do LLVM do Alpine Linux. O luna fixa a versão exata em `scripts/alpine.lock`.

## Como as peças rodam

O driver do Clang trabalha em duas etapas. Ele transforma as suas opções em uma lista de tarefas, e executa cada tarefa. O luna mantém as duas etapas dentro de si:

- **As tarefas de compilação** executam o luna de novo, com uma opção que o manda compilar um arquivo. Uma falha na compilação para só aquela tarefa, e cada tarefa começa com o estado global limpo, como faria um Clang separado.
- **A tarefa de ligação** executa o LLD, que também está dentro do luna.

O compilador nunca executa nenhum programa além de si mesmo. Essa é a regra que torna possível [um binário só](../concepts/binary.md): nada na sua máquina é chamado.

## Os padrões ficam em um arquivo

Os padrões de cada alvo ficam em um arquivo de configuração do Clang, `luna.cfg`, dentro do pacote do alvo. O caminho dele aparece na saída de `luna cc --version`. Para `x86_64`, ele define o sysroot, que guarda a biblioteca C e os seus cabeçalhos. Ele seleciona o compiler-rt e o libunwind como bibliotecas de runtime, a libc++ como biblioteca C++, o LLD como linker e a ligação estática. Você pode ler o arquivo para ver exatamente o que uma compilação usa.

## As outras ferramentas

O luna também contém as ferramentas do LLVM que acompanham um compilador, com os mesmos argumentos dos programas originais:

- `ar` cria bibliotecas estáticas, e `ranlib` as indexa.
- `nm` lista os símbolos de um arquivo objeto.
- `objcopy` e `strip` alteram arquivos objeto.
- `readelf` mostra a estrutura de um arquivo ELF, como em `luna readelf -h dist/hello`.

## O que um binário estático não consegue fazer

Um binário estático não tem carregador dinâmico, então alguns sanitizadores não conseguem rodar nele. O luna os recusa quando você os pede:

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

O sanitizador de comportamento indefinido, `-fsanitize=undefined`, funciona, e também funcionam a cobertura e as opções de perfilamento.

Veja também: [Autocompilação](selfhosting.md), onde o compilador se constrói.
