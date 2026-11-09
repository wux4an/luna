---
title: Um binário
order: 10
---

# Um binário

O luna é um único executável. Ele contém a máquina virtual do Lua 5.1, a biblioteca padrão, a linha de comando e um compilador completo de C e C++. O compilador é o Clang, com o LLVM para gerar código e o LLD para a ligação. O arquivo tem cerca de 257 MiB, e a maior parte é o compilador.

O luna é construído em duas camadas. A camada da frente é em C e Lua: a VM, os módulos de `@std` e os comandos. A camada de trás é em C++: o compilador, construído uma vez a partir de fontes fixadas. As duas camadas se comunicam por uma pequena interface em C que passa listas simples de argumentos. Nenhum tipo de C++ atravessa essa interface.

## Por que não usar ferramentas do sistema

O luna nunca chama um programa instalado na sua máquina. Ele não precisa de `cc`, `ld`, `ar` nem de um `PATH`. Você pode verificar isso executando o compilador com um ambiente vazio:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

O compilador dentro do luna planeja o trabalho do mesmo modo que o Clang. Cada etapa de compilação executa o luna de novo, em um modo que compila um arquivo. A etapa de ligação executa o LLD, que também está dentro do luna. O compilador nunca executa outro programa.

A alternativa é o desenho usual, em que um driver de compilação chama o `cc`, o `ld` e o `ar` do sistema. Esse desenho gera um executável pequeno, e usa as ferramentas que você já tem. Mas o resultado passa a depender do que estiver instalado, e cada máquina precisa das versões certas antes de qualquer compilação. O luna escolheu o outro lado. As mesmas fontes geram os mesmos bytes, não importa o caminho do projeto ou o diretório de onde você compila.

## O custo

O executável é grande. Você o constrói uma vez, a partir do código-fonte, com o xmake e o Docker. Depois disso, ele não precisa de mais nada para rodar: mantenha-o junto com o diretório `lib/` e ele funciona. A primeira compilação de um programa para um alvo pode levar minutos, porque o luna compila cada módulo padrão que o programa usa para esse alvo. As compilações seguintes reaproveitam o cache.

## As partes do binário

- **A VM e os comandos.** O comando `luna` é um programa em Lua construído sobre `@std.cli`, então a ajuda e os erros seguem a biblioteca padrão.
- **O compilador.** `luna cc` e `luna c++` aceitam as opções do Clang. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` e `readelf` são as ferramentas do LLVM, com os mesmos argumentos.
- **Os dados.** Os pacotes de alvo, com a biblioteca C e os cabeçalhos de cada alvo, são arquivos ao lado do executável, em `lib/luna/`. O luna os encontra a partir da própria localização, então um link simbólico para `luna` também funciona.

Veja também: [Executar e compilar](runtime.md), sobre como o seu programa vira um binário, e [Um compilador de C por dentro](../curiosities/compiler.md), sobre o compilador.
