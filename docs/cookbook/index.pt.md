---
title: Livro de receitas
order: 70
---

# Livro de receitas

Cada receita resolve um problema em cerca de dez a trinta linhas. O código roda como está, e a sua saída aparece abaixo dele.

- [Ler um arquivo JSON para uma tabela](readjson.md): decodificar JSON e verificar o resultado.
- [Ler flags e argumentos](args.md): analisar as flags sem imprimir a ajuda diante de um argumento errado.
- [Repetir uma chamada com espera crescente](retry.md): esperar mais a cada tentativa falha.
- [Ler as últimas linhas de um arquivo](tail.md): manter na memória apenas as linhas de que você precisa.
- [Servir um diretório de arquivos](static.md): responder requisições de arquivos com um middleware.
- [Inserir uma linha ou atualizá-la](upsert.md): gravar uma linha em uma única instrução.
- [Executar trabalho em várias threads](workers.md): rodar funções em threads e coletar os resultados.
- [Calcular o hash de um arquivo grande por partes](hashfile.md): ler e calcular o hash de um arquivo de qualquer tamanho.
- [Converter CSV para JSON](csvjson.md): transformar linhas com cabeçalho em objetos JSON.
- [Extrair um arquivo zip com segurança](unzip.md): extrair um arquivo compactado em um diretório vazio.
- [Parar com segurança com Ctrl-C](shutdown.md): encerrar um laço ao receber um sinal e fechar o que estiver aberto.
- [Limitar a frequência de uma chamada](ratelimit.md): permitir rajadas curtas e uma taxa constante.
