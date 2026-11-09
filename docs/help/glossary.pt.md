---
title: Glossário
order: 40
---

# Glossário

As palavras que o luna usa, com o seu significado na documentação do luna.

| Termo | Significado |
|---|---|
| binário | Um executável que o `luna build` gera. Ele roda um programa, com o runtime do Lua dentro. |
| bytecode | A forma compilada de um arquivo Lua, que o luna executa e guarda em cada binário. |
| cache | O diretório onde o `luna build` guarda o runtime compilado e os módulos de @std. Veja [Variáveis de ambiente](../reference/environment.md). |
| chunk | Um trecho de código Lua que é carregado e executado como uma unidade. |
| código | O identificador que o luna imprime com cada mensagem, como `E0299` ou `L1002`. Veja [Códigos de erro e de lint](../reference/codes.md). |
| doctest | Um exemplo em um comentário de documentação ou em um guia, que o luna executa como teste. |
| entrada | O script que o `luna run` inicia, ou que o `luna build` transforma em binário. |
| convenção de erro | A forma como uma função de `@std` informa uma falha: ela retorna `nil`, uma mensagem e um código. |
| guia | Uma página do site de documentação, escrita em Markdown no diretório `docs/`. |
| item | Uma função, um valor, um tipo ou um método documentado pelo `luna doc`. |
| nível | Quão rígido é um lint: `allow` fica em silêncio, `warn` é um aviso e `deny` é um erro. |
| lint | Uma verificação que o `luna lint` faz sobre o código Lua. |
| LuaLS | O servidor de linguagem Lua que o luna executa para o lint, a formatação, a documentação e o suporte a editores. Ele vem com o luna. |
| módulo | Um arquivo Lua que o `require` carrega, ou um módulo padrão de `@std`. |
| módulo misto | Um módulo de @std com uma API em Lua sobre um núcleo nativo. O núcleo faz o trabalho que o Lua não faz bem. |
| projeto | Um diretório com um arquivo `Luna.toml`. |
| raiz | O diretório de um projeto: o diretório mais próximo com `Luna.toml`. Os nomes dos módulos são relativos a ele. |
| script | Um arquivo Lua que o `luna run` executa. |
| binário estático | Um executável que não precisa de biblioteca compartilhada na máquina onde roda. O luna os gera com a biblioteca C musl. |
| alvo | O sistema operacional e a CPU para os quais um binário é gerado, como `linux/arm64`. Veja [Alvos e modos de otimização](../reference/targets.md). |
| tarefa | Uma unidade de trabalho que a [`@std.async`] executa enquanto outras tarefas esperam. |
| triple | Um alvo escrito como `cpu-fornecedor-sistema-ambiente`, como `aarch64-unknown-linux-musl`. |
