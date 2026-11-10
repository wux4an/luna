---
title: Um tour pelo Lua
order: 20
---

# Um tour pelo Lua

Este tour ensina toda a linguagem Lua 5.1 que o luna executa. Ele é para leitores que conhecem outra linguagem de programação e nunca usaram Lua. Ao final, você consegue ler e escrever qualquer programa Lua 5.1, e sabe como cada recurso se comporta.

Cada página tem exemplos pequenos com os resultados mostrados. Execute-os, altere-os e veja o que acontece. Cada página se basta, então você pode lê-las em qualquer ordem, mas a ordem abaixo parte do básico.

O luna executa Lua 5.1. Versões posteriores do Lua acrescentam recursos que o Lua 5.1 não tem, então código escrito para elas pode não rodar aqui. A página [Armadilhas do Lua 5.1](gotchas.md) lista as diferenças que mais surpreendem as pessoas.

Para executar um exemplo, salve-o num arquivo e passe o arquivo para `luna run`:

```sh
luna run example.lua
```

As páginas seguem esta ordem:

1. [Valores e tipos](values.md)
2. [Variáveis, escopo e operadores](variables.md)
3. [Tabelas](tables.md)
4. [Funções e closures](functions.md)
5. [Controle de fluxo](control.md)
6. [Strings e padrões](strings.md)
7. [Erros](errors.md)
8. [Módulos e require](modules.md)
9. [Metatabelas e objetos](objects.md)
10. [Corrotinas](coroutines.md)
11. [Armadilhas do Lua 5.1](gotchas.md)

O comando `luna --tour` serve a documentação do luna, incluindo este tour, no seu computador.

Próximo: [Valores e tipos](values.md).
