---
title: Executar e compilar
order: 20
---

# Executar e compilar

O `luna run` e um binário gerado pelo `luna build` executam o seu programa no mesmo runtime de Lua 5.1. O runtime é um único arquivo em C, `src/runtime/runtime.c`, que os dois caminhos usam. Ele preenche `arg`, imprime um traceback quando o programa falha e define o código de saída, como faz o programa `lua` padrão. Como os dois caminhos compartilham o mesmo runtime, um programa se comporta da mesma forma em ambos.

O que muda é de onde vêm os módulos e como os erros aparecem.

- **`luna run`** encontra os módulos no disco, no diretório do script e no diretório `lib/` dele. Ele também mostra os códigos de erro do luna e a linha do código, como mostra [Seu primeiro programa](../start/hello.md).
- **Um binário** tem os seus módulos dentro de si. Ele nunca lê um módulo do disco. Ele imprime a mensagem do Lua e o traceback, sem o quadro de código do luna. Um programa que falha nos dois modos mostra:

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## O que o luna build faz

O `luna build` gera o binário nestas etapas:

1. Compila o script para bytecode do Lua, dentro do luna.
2. Encontra as chamadas `require` no bytecode, e não no texto. Um comentário ou uma string não consegue acrescentar um módulo. Ele segue cada módulo do mesmo modo, então todo módulo que o programa precisa entra no binário.
3. Compila a VM do Lua e o runtime para o alvo, uma única vez. Guarda o resultado em um cache. O cache fica em `LUNA_CACHE_DIR`, ou em `$XDG_CACHE_HOME/luna`, ou em `~/.cache/luna`.
4. Escreve um arquivo em C que contém o bytecode e uma tabela de módulos. Esse arquivo em C não tem código próprio.
5. Liga o runtime em cache, o arquivo em C e os módulos nativos de `@std` que o programa usa.

O binário inicia sem analisar o código-fonte. O bytecode dele já está pronto para rodar.

## Por que o binário é pequeno

Um binário contém a VM, o runtime, o bytecode e apenas os módulos de `@std` que o programa requer. A biblioteca C é ligada de forma estática, então o binário não precisa de interpretador nem de biblioteca compartilhada. O mesmo projeto gera estes tamanhos:

| Modo | Tamanho em bytes | Use quando |
|---|---|---|
| `-O speed` (o padrão) | 272,152 | você quer o código mais rápido |
| `-O size` | 235,192 | você envia por uma conexão lenta |
| `-O debug` | 1,174,992 | você depura o próprio binário |

Os tamanhos vêm de um projeto com um `print` e um módulo. Um programa que usa mais módulos de `@std` fica maior. O relatório de compilação lista os módulos incluídos.

## O custo

O luna poderia copiar o código-fonte para dentro do binário e analisá-lo na inicialização, como fazem muitas ferramentas. Em vez disso, ele compila o código, então a inicialização faz menos trabalho, e o binário nunca depende de um arquivo de código-fonte presente. O custo é que a compilação precisa do luna. O binário sozinho basta para rodar o programa.

Veja também: [Projetos e raízes](roots.md), sobre como os módulos são encontrados, e [Alvos](targets.md), sobre os alvos.
