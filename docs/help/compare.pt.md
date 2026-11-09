---
title: luna e outras ferramentas
order: 30
---

# luna e outras ferramentas

Esta página compara o luna com as ferramentas que as pessoas mais costumam considerar para o mesmo trabalho. Cada seção diz o que a outra ferramenta faz bem, quando o luna é a melhor escolha e quando não é.

## Lua puro e LuaRocks

O Lua 5.1 puro é um interpretador pequeno. O LuaRocks instala bibliotecas que outros publicaram. O luna roda o Lua 5.1.5, então código escrito para o Lua puro roda no `luna run`. O luna acrescenta os módulos padrão de `@std` para arquivos, redes, bancos de dados, texto e mais. Ele também gera binários, e inclui um linter, um formatador e uma ferramenta de documentação.

Escolha o luna quando quiser um único executável que faça tudo isso, com um binário como resultado. Escolha o Lua puro com o LuaRocks quando precisar de uma biblioteca que só o LuaRocks tem. O luna ainda não tem um gerenciador de pacotes: o `luna add` não está implementado.

## LuaJIT

O LuaJIT implementa o Lua 5.1 com um compilador just-in-time e uma interface de funções estrangeiras (FFI) para chamar bibliotecas C. O luna não tem JIT. Ele roda o interpretador padrão do Lua 5.1, e não tem FFI.

Escolha o LuaJIT quando um programa passa o tempo em laços numéricos intensos, ou quando chama bibliotecas C pela FFI. Escolha o luna quando quiser um binário estático único com a biblioteca padrão, um compilador e as outras ferramentas deste site.

## Deno e Bun

O Deno e o Bun executam JavaScript e TypeScript. Cada um tem uma biblioteca padrão grande e um ecossistema de pacotes, e cada um consegue gerar um executável único a partir de um programa.

Escolha o Deno ou o Bun quando a sua equipe escreve JavaScript ou TypeScript, ou quando precisa de pacotes do npm. Escolha o luna quando o seu código é Lua, ou quando quer um binário estático que não precise de um compilador no sistema.

## Go

O Go compila para binários estáticos. Ele tem tipos estáticos, uma biblioteca padrão grande e concorrência embutida na linguagem.

Escolha o Go quando um programa precisa de tipos estáticos, ou quando quer um ecossistema maduro e uma equipe que já conhece Go. Escolha o luna quando o código é Lua, quando usuários ou operadores devem alterar os scripts sem recompilar, ou quando a sua equipe conhece Lua.

## Quando não usar o luna

Use outra ferramenta quando uma destas situações for verdadeira:

- Você precisa de um binário para Windows, macOS ou WebAssembly. O luna ainda não os gera.
- Você precisa de uma versão estável. O luna está em pré-alpha, e os seus comandos e saídas podem mudar.
- Você precisa de uma biblioteca que existe só no LuaRocks ou só com o LuaJIT.

## Veja também

- [Perguntas](faq.md): respostas curtas sobre o que o luna é e o que não é.
- [Alvos e modos de otimização](../reference/targets.md): os alvos que o luna gera hoje.
