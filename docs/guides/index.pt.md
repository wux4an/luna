---
title: Guias práticos
order: 40
---

# Guias práticos

Cada guia responde a uma pergunta. Encontre o objetivo que você tem e leia o guia correspondente. Os exemplos que rodam são testados, então mostram o que o luna faz hoje.

## Ferramentas

- [Reiniciar a cada salvamento](watch.md): roda um script ou os testes de novo quando um arquivo muda.
- [Organizar e filtrar testes](tests.md): dê nomes aos arquivos, agrupe os testes e rode apenas alguns.
- [Medir o desempenho do código](bench.md): meça quanto tempo uma função leva.
- [Ver como os módulos se encaixam](graph.md): uma árvore, uma imagem ou um mapa de tamanhos dos módulos do programa, com `luna graph`.
- [Configurar o linter](lint.md): encontre problemas, mude os níveis e corrija.
- [Formatar código](format.md): mantenha a disposição do código igual em todos os arquivos.
- [Documentar o seu código](document.md): escreva comentários de documentação e gere o site.
- [Configurar um projeto](config.md): defina a entrada, a saída, os alvos e os testes no `Luna.toml`.
- [Executar as tarefas de um projeto](project-tasks.md): dê nome aos trabalhos no `Luna.toml` e execute-os com `luna task`.
- [Usar bibliotecas de outros](dependencies.md): adicione bibliotecas git com `luna add` e mantenha-os fiéis com `luna tidy`.
- [Usar o luna dentro do LÖVE, Cuberite e outros motores](bridge.md): acesse o `@std` a partir do Lua de um motor, com `luna bridge`.

## Compilação

- [Compilar para outra CPU](cross.md): gere um binário para outro alvo.
- [Deixar o binário menor](size.md): escolha a otimização e mantenha o binário pequeno.
- [Embutir arquivos no binário](embed.md): inclua os arquivos que o programa lê.
- [Compilar C com o luna cc](native.md): compile programas em C com o compilador dentro do luna.
- [Execute código antes da compilação](build-script.md): gere módulos, compile C e baixe fontes com `build.lua`.

## Programas

- [Ler, escrever e vigiar arquivos](files.md): trabalhe com arquivos, diretórios e caminhos.
- [Ler arquivos de configuração](settings.md): leia TOML, YAML, JSON, `.env` e variáveis de ambiente.
- [Escrever um aplicativo de linha de comando](commands.md): interprete flags, argumentos e subcomandos.
- [Servir HTTP](server.md): rotas, middleware e respostas.
- [Chamar uma API HTTP](client.md): envie requisições e leia as respostas.
- [Usar um banco de dados](database.md): SQLite, transações e migrações.
- [Executar coisas ao mesmo tempo](tasks.md): tarefas, grupos, canais e limites de tempo.
- [Executar outros programas](processes.md): inicie processos e leia a saída deles.
- [Analisar texto](parsing.md): padrões, expressões regulares, analisadores e CSV.
- [Trabalhar com datas e fusos horários](dates.md): leia, formate e converta horários.
- [Fazer hash de senhas e criptografar dados](secrets.md): senhas, hashes, chaves e valores aleatórios.
- [Traduzir um programa](translate.md): mensagens em vários idiomas, com plurais.
- [Renderizar texto e HTML](templates.md): templates com valores e HTML seguro para escrever.
