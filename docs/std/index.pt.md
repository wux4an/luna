---
title: A biblioteca padrão
order: 60
---

# A biblioteca padrão

A biblioteca padrão, `@std`, tem 60 módulos. Cada um é carregado com `require("@std.<name>")`, e `std.<name>` também funciona. Os módulos estão agrupados por tema nas páginas desta seção. Cada módulo é documentado com todas as suas funções, e cada exemplo da sua documentação é testado.

| Módulo | Para que serve |
|---|---|
| [`@std.archive`] | Lê, escreve e extrai arquivos `tar` e `zip`, sem deixar um arquivo hostil sair do seu diretório. |
| [`@std.async`] | Tarefas, grupos, canais, tempos limite e cancelamento, sobre um único laço de eventos. |
| [`@std.bench`] | Benchmarks que relatam o tempo e a taxa de cada função. |
| [`@std.bit`] | Operações de bits sobre inteiros. |
| [`@std.bytes`] | Dados binários em strings: montar, ler e dividir bytes. |
| [`@std.cc`] | Roda os compiladores C e C++ do luna a partir de um script, com `luna run`. |
| [`@std.class`] | Classes com herança, e verificações da classe de um objeto. |
| [`@std.cli`] | Programas de linha de comando com flags, comandos, ajuda e perguntas. |
| [`@std.collections`] | Mapas ordenados, conjuntos, filas, heaps, contadores e um cache LRU. |
| [`@std.color`] | Cores e estilos para a saída do terminal, com paletas e gradientes. |
| [`@std.compress`] | Compressão gzip, zlib, deflate, brotli e zstd. |
| [`@std.crypto`] | Resumos, chaves, assinaturas, criptografia e derivação de chaves. |
| [`@std.csv`] | Linhas e registros CSV, com cabeçalhos. |
| [`@std.datetime`] | Datas, horas e fusos horários do banco de dados IANA. |
| [`@std.dotenv`] | Arquivos `.env` com linhas `NAME=value`. |
| [`@std.embed`] | Arquivos que o `luna build` coloca dentro de um binário. |
| [`@std.encoding`] | Base64, base32, base58, hex, percent e outras codificações de bytes. |
| [`@std.env`] | Variáveis de ambiente, o diretório atual e os diretórios usuais de uma pessoa. |
| [`@std.fmt`] | Formata números, tamanhos, tabelas e formas do plural para as pessoas. |
| [`@std.fs`] | Lê, escreve, lista e vigia arquivos e diretórios. |
| [`@std.hash`] | Hashes rápidos como CRC-32, xxHash e FNV, para tabelas e somas de verificação. |
| [`@std.html`] | Analisa HTML como um navegador faz, e escapa texto para ele. |
| [`@std.http`] | Códigos de status HTTP, erros e cabeçalhos. |
| [`@std.i18n`] | Mensagens traduzidas, com as formas do plural de cada idioma. |
| [`@std.ini`] | Arquivos INI, com as suas seções e chaves. |
| [`@std.int64`] | Inteiros de 64 bits, que um número Lua não guarda com exatidão. |
| [`@std.iter`] | Iteradores sobre intervalos, strings, tabelas e listas. |
| [`@std.json`] | JSON, com JSON Lines e inteiros exatos. |
| [`@std.log`] | Logs com níveis e campos, como texto ou JSON. |
| [`@std.markdown`] | Markdown como árvore de sintaxe ou como HTML, com front matter. |
| [`@std.math`] | Matemática além da biblioteca math do Lua: limitação, interpolação e funções de inteiros. |
| [`@std.mime`] | O tipo MIME de um nome de arquivo, e as extensões de um tipo. |
| [`@std.net`] | Sockets TCP e Unix, UDP, DNS e endereços IP. |
| [`@std.password`] | Hash de senhas com Argon2id, e verificações de hashes bcrypt. |
| [`@std.path`] | Une, divide e limpa caminhos como texto, sem tocar no disco. |
| [`@std.pattern`] | Globs de nomes de arquivo, como `*.lua` e `**`. |
| [`@std.peg`] | Analisadores construídos a partir de regras, com LPeg. |
| [`@std.process`] | Roda outros programas, lê a sua saída e conversa com eles enquanto rodam. |
| [`@std.random`] | Números aleatórios: um gerador com semente para testes e um seguro para segredos. |
| [`@std.regex`] | Expressões regulares com PCRE2 e o seu JIT. |
| [`@std.schema`] | Verifica se um valor tem a forma que uma descrição indica. |
| [`@std.semver`] | Versões semânticas: analisar, comparar e casar intervalos. |
| [`@std.serialize`] | Valores Lua como código-fonte Lua, e de volta, em uma ordem determinística. |
| [`@std.shlex`] | Divide e junta linhas de comando como um shell as lê. |
| [`@std.signal`] | Manipuladores dos sinais que o sistema envia a um programa, como o Ctrl-C. |
| [`@std.sql`] | Tabelas declaradas em Lua, consultas, relações, transações e migrações. |
| [`@std.sqlite`] | Um banco de dados SQLite, com padrões seguros. |
| [`@std.tablex`] | Funções auxiliares para tabelas: copiar, mesclar, filtrar, encontrar e comparar. |
| [`@std.template`] | Templates de texto e HTML, com saída escapada. |
| [`@std.test`] | Testes com grupos, casos em tabela, snapshots, espiões e tempo falso. |
| [`@std.text`] | Remove espaços, divide, preenche, quebra e muda a caixa de um texto. |
| [`@std.time`] | A hora atual, o relógio monotônico, durações e pausas. |
| [`@std.tls`] | Conexões e servidores TLS, com certificados. |
| [`@std.toml`] | Documentos TOML, como os usados em configurações. |
| [`@std.tty`] | Terminais: cores, cursor, tamanho da tela e teclas. |
| [`@std.url`] | URLs como o padrão WHATWG as analisa, e strings de consulta. |
| [`@std.utf8`] | Textos UTF-8: caracteres, comprimentos, caixa, normalização e largura. |
| [`@std.uuid`] | UUIDs, ULIDs e identificadores ordenados pelo tempo. |
| [`@std.xml`] | Documentos XML: analisar, escrever e encontrar elementos. |
| [`@std.yaml`] | Documentos YAML, com o esquema central do YAML 1.2. |

## Qual módulo você precisa?

- Para ler ou escrever um arquivo de configuração: [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] ou [`@std.dotenv`]. Veja [Leia arquivos de configuração](../guides/settings.md).
- Para trabalhar com arquivos e diretórios: [`@std.fs`] e [`@std.path`].
- Para rodar outro programa: [`@std.process`].
- Para criar um programa de linha de comando: [`@std.cli`].
- Para servir ou chamar HTTP: [`@std.http.server`] e [`@std.http.client`].
- Para guardar dados em um banco de dados: [`@std.sqlite`] ou [`@std.sql`].
- Para fazer hash de uma senha: [`@std.password`]. Para criptografar ou assinar dados: [`@std.crypto`].
- Para rodar trabalhos ao mesmo tempo: [`@std.async`].
- Para casar texto: [`@std.regex`] para expressões regulares, ou [`@std.pattern`] para nomes de arquivo.
- Para trabalhar com datas e fusos horários: [`@std.datetime`].
- Para escrever testes: [`@std.test`]. Para medir velocidade: [`@std.bench`].

## Veja também

- [Guias práticos](../guides/index.md): tarefas que usam vários módulos juntos.
- [Referência](../reference/index.md): as flags, as configurações e os códigos do luna.
