---
title: O luna compila o luna
order: 10
---

# O luna compila o luna

O luna é escrito em Lua e C, e contém um compilador de C e C++. Por isso o luna pode construir a si mesmo. Esta página explica como a cadeia funciona, e por que o luna a verifica em todo bootstrap.

## Três gerações

O primeiro luna precisa de um compilador, e o luna não consegue compilar a si mesmo antes de existir. Então a cadeia começa de fora, e cada geração constrói a seguinte.

1. **A geração 0** é construída em um contêiner Docker com Alpine Linux. O contêiner constrói o linker LLD e as partes do backend que o luna liga. Depois constrói um `luna` apenas com o compilador, sem Lua dentro. Esta é a única etapa que usa um compilador que o próprio luna não construiu.
2. **A geração 1** é construída pelo xmake. Ela compila o luna inteiro, o código Lua e os módulos de `@std`, com a geração 0. O resultado é `./luna`, o executável que você usa.
3. **As gerações 2 e 3** são construídas pelo luna. O `./luna` constrói a geração 2 a partir das mesmas fontes, e a geração 2 constrói a geração 3.

## A verificação do bootstrap

O `xmake bootstrap` executa as etapas dois e três sem Docker e sem nenhuma ferramenta do seu sistema. Ele constrói a geração 2 a partir do `./luna`, depois a geração 3 a partir da geração 2. Compara os dois arquivos pelos seus hashes SHA-256:

- Se forem diferentes, a compilação falha com `self-hosting NOT reproducible: gen 2 != gen 3`.
- Se forem iguais, imprime `fixed point: gen 2 == gen 3 byte for byte`. Depois roda os testes rápidos com a geração 3, então os testes verificam o compilador que a cadeia produziu.

O nome *ponto fixo* vem da matemática. Um compilador está em um ponto fixo quando compilar a si mesmo gera o mesmo compilador de novo.

## Por que a verificação importa

Se o compilador tivesse um bug que alterasse a sua própria saída, a geração 2 e a geração 3 seriam diferentes, e a verificação detectaria o problema. Quando são iguais, a cadeia mostra duas coisas. O luna consegue se construir sem nada de fora, e a sua saída depende apenas das suas fontes e opções.

## A alternativa

O luna poderia distribuir um compilador já pronto e construir a partir dele. Seria mais rápido, mas o primeiro compilador seria um arquivo que ninguém consegue verificar. Em vez disso, o luna constrói a geração 0 a partir de fontes fixadas, então cada versão da cadeia é uma que você pode reconstruir.

Veja também: [Um compilador de C por dentro](compiler.md), sobre o que o compilador contém, e [Um binário](../concepts/binary.md), sobre por que o binário é grande.
