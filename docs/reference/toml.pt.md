---
title: Luna.toml
order: 20
---

# Luna.toml

O `Luna.toml` marca um projeto. O luna o lê a partir do diretório mais próximo que o contenha, primeiro o diretório atual e depois cada diretório pai. O arquivo tem sete tabelas: `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` e `[doc]`. Toda tabela e toda chave são opcionais, exceto `[package]`, com o seu `name` e a sua `version`. Tabelas e chaves desconhecidas são erros.

Um arquivo completo com os padrões escritos:

```toml
[package]
name = "greeter"
version = "0.1.0"
description = "Greets people."

[build]
entry = "src/main.lua"
output = "dist"
optimize = "speed"
targets = ["linux/amd64"]
allow = []

[test]
paths = ["tests", "src"]
timeout = 60
jobs = 0
```

## `[package]`

O pacote é obrigatório. O seu nome é o nome do projeto e do binário.

| Chave | Tipo | Padrão | Significado |
|---|---|---|---|
| `name` | texto | obrigatório | O nome do pacote: `[a-z][a-z0-9_-]*`, com no máximo 64 caracteres. |
| `version` | texto | obrigatório | `MAJOR.MINOR.PATCH`, como `0.1.0`, com um sufixo `-` ou `+` opcional. |
| `description` | texto | nenhum | Uma frase sobre o projeto. |
| `modules` | string | `"src"` | Onde estão os módulos de um projeto biblioteca, para os projetos que dependem dele. |

## `[build]`

Configurações do `luna build` no modo de projeto. As flags do `luna build` as substituem.

| Chave | Tipo | Padrão | Significado |
|---|---|---|---|
| `entry` | caminho ou `false` | `src/main.lua` | O script de entrada do programa. `false` significa que não há programa: só o script de compilação roda. |
| `output` | caminho | `dist` | O diretório dos binários. |
| `optimize` | `speed`, `size` ou `debug` | `speed` | Para o que o binário é otimizado. Veja [Alvos e modos de otimização](targets.md). |
| `targets` | lista de textos | `[]` | Os alvos para os quais gerar, como `"linux/arm64"`. Uma lista vazia significa esta máquina. |
| `script` | caminho ou `false` | `build.lua` | O script de compilação, que roda antes da compilação. `false` não roda nenhum. Veja [Execute código antes da compilação](../guides/build-script.md). |
| `allow` | lista de textos | `[]` | Permissões que o script tem sem perguntar: `net`, `run:<nome>`, `env:<NOME>` e `read:<caminho>`. |

Um caminho é relativo ao projeto e não pode conter os componentes `.` ou `..`.

## `[test]`

Configurações do `luna test`.

| Chave | Tipo | Padrão | Significado |
|---|---|---|---|
| `paths` | lista de caminhos | `["tests", "src"]` | Onde o `luna test` procura arquivos de teste. |
| `timeout` | número inteiro de segundos | `60` | O limite de tempo de cada arquivo de teste. `0` significa sem limite. |
| `jobs` | número inteiro | `0` | Os arquivos de teste que rodam ao mesmo tempo. `0` significa um por núcleo. |

## `[tasks]`

Os trabalhos do projeto, executados por `luna task`. Cada tarefa é uma tabela com o nome da sua chave: `[tasks.gen]`. Veja [Execute as tarefas de um projeto](../guides/project-tasks.md).

| Chave | Tipo | Padrão | Significado |
|---|---|---|---|
| `desc` | texto | nenhum | Uma linha que `luna task` mostra na sua lista. |
| `script` | caminho | nenhum | Um arquivo Lua, executado como `luna run <arquivo>` a partir da raiz do projeto. |
| `luna` | lista de textos | nenhum | Os argumentos do próprio luna: `["test", "--filter", "fs"]` executa `luna test --filter fs`. Não pode ser vazio. |
| `depends` | lista de nomes | nenhum | As tarefas que rodam antes desta, na ordem escrita. |
| `env` | tabela de textos | nenhum | Variáveis adicionadas ao ambiente da tarefa. |

```toml
[tasks.check]
desc = "Tudo o que se executa antes de um commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- Um nome segue `[a-z0-9][a-z0-9_:-]*` e tem no máximo 64 caracteres.
- Uma tarefa tem no máximo uma das chaves `script` e `luna`. Uma tarefa sem nenhuma é um grupo e precisa de `depends`.
- Cada nome em `depends` é uma tarefa, e nenhuma cadeia de `depends` volta à sua própria tarefa.
- O caminho de `script` é relativo ao projeto e segue as regras dos caminhos acima. O arquivo pode faltar quando o `Luna.toml` é carregado: `luna task` o verifica quando a tarefa está prestes a rodar.
- O luna verifica `[tasks]` sempre que carrega o `Luna.toml`, para qualquer comando.

## `[dependencies]`

As bibliotecas que o projeto usa (veja [Usar bibliotecas de outros](../guides/dependencies.md)). Uma chave é o nome de uma dependência: `<host>/<caminho>`, o caminho de um repositório git. Um valor é uma string de requisito, ou uma tabela com exatamente uma de `version` e `commit`. luna add escreve esta tabela, ordenada, e mantém os comentários de suas linhas; o resto do arquivo fica como está. `Luna.lock` fixa os arquivos exatos.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Um requisito git `v1.2.0` significa `>= 1.2.0, < 2.0.0` (`0.x`: abaixo da próxima menor). Um nome inválido é `E1201`, um valor inválido `E0603`.

## `[lint]`

Configurações do `luna lint`, e das verificações que `luna build`, `luna run` e `luna test` fazem com ele.

| Chave | Tipo | Padrão | Significado |
|---|---|---|---|
| `enabled` | booleano | `true` | `false` desliga as verificações que `luna build`, `luna run` e `luna test` fazem. O `luna lint` continua rodando. |
| `exclude` | lista de textos | `[]` | Padrões glob dos arquivos que o linter ignora. |
| `globals` | lista de textos | `[]` | Nomes globais que estão definidos, por exemplo `"love"`. |
| `levels` | tabela | `{}` | O nível de cada lint, por código, por nome ou por grupo. Veja abaixo. |

Os níveis são `"allow"`, `"warn"` ou `"deny"`. Um grupo é um de `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` e `doc`. Um código ou um nome é um só lint, por exemplo `L3005` ou `redundant-return`:

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

A linha de comando muda estes níveis para uma execução: `-W`, `-A` e `-D` em [Verifique seu código](../guides/lint.md).

## `[fmt]`

Configurações do `luna fmt`. Cada chave é uma opção do formatador, pelo seu nome. O padrão é o estilo do luna: dois espaços, linhas de 120 colunas e aspas duplas. `exclude` é uma lista de padrões glob dos arquivos que o `luna fmt` ignora. `sort_requires` (`true` ou `false`, padrão `true`) ordena o bloco inicial de linhas `local x = require("module")` pelo módulo.

| Opção | Valores | Padrão |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | um número inteiro, de 1 a 10000 | `2` |
| `tab_width` | um número inteiro, de 1 a 10000 | `2` |
| `continuation_indent` | um número inteiro, de 1 a 10000 | `2` |
| `max_line_length` | um número inteiro, de 1 a 10000 | `120` |
| `quote_style` | `double`, `single`, `none` | `double` |
| `end_of_line` | `lf`, `crlf`, `cr`, `auto` | `lf` |
| `detect_end_of_line` | `true`, `false` | `false` |
| `insert_final_newline` | `true`, `false` | `true` |
| `table_separator_style` | `comma`, `semicolon` | `comma` |
| `trailing_table_separator` | `always`, `never`, `smart`, `keep` | `smart` |
| `call_arg_parentheses` | `always`, `keep`, `remove`, `remove_string_only`, `remove_table_only` | `always` |
| `break_table_list` | `smart`, `never`, `lazy` | `smart` |
| `remove_call_expression_list_finish_comma` | `true`, `false` | `true` |
| `space_around_table_field_list` | `true`, `false` | `true` |
| `space_before_function_open_parenthesis` | `true`, `false` | `false` |
| `space_before_function_call_open_parenthesis` | `true`, `false` | `false` |
| `space_before_closure_open_parenthesis` | `true`, `false` | `false` |
| `space_inside_function_call_parentheses` | `true`, `false` | `false` |
| `space_inside_function_param_list_parentheses` | `true`, `false` | `false` |
| `space_inside_square_brackets` | `true`, `false` | `false` |
| `space_around_table_append_operator` | `true`, `false` | `false` |
| `space_around_math_operator` | `true`, `false`, `no_space_asym` | `true` |
| `space_around_concat_operator` | `always`, `none`, `no_space_asym` | `always` |
| `space_around_logical_operator` | `true`, `false` | `true` |
| `space_after_comma` | `true`, `false` | `true` |
| `space_after_comma_in_for_statement` | `true`, `false` | `true` |
| `space_before_inline_comment` | `keep` ou um número de espaços | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

Por exemplo, para usar tabulações e 100 colunas:

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

Veja [Formate seu código](../guides/format.md) para saber como as opções se aplicam.

## `[doc]`

Configurações do `luna doc`: o site que ele gera e para onde os nomes apontam.

| Chave | Tipo | Padrão | Significado |
|---|---|---|---|
| `output` | caminho | `dist/doc` | O diretório do site. |
| `title` | texto | o nome do pacote | O título do site. |
| `logo` | caminho | nenhum | Uma imagem na barra superior. Também é o ícone, a menos que `favicon` esteja definido. |
| `favicon` | caminho | nenhum | O ícone do site. |
| `accent` | `#rrggbb` | nenhum | A cor de destaque. As cores claras e escuras são derivadas dela. |
| `theme` | tabela | nenhum | As cores do site, por nome: veja [`[doc.theme]`](#doctheme). |
| `css` | caminho | nenhum | Uma folha de estilo adicionada depois da do luna. |
| `fonts` | `luna` ou `system` | `luna` | As fontes do site. |
| `guides` | caminho | `docs` | O diretório das páginas de guia. |
| `source` | texto | nenhum | Uma URL com `{path}` e `{line}` para os links "source". |
| `std_url` | texto | nenhum | Para onde os nomes de @std apontam. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` ou `ca` | `en` | O idioma da interface do site e dos guias. As traduções dos guias (`name.es.md`) são geradas em `es/`: veja [Traduza os guias](../guides/document.md#traduza-os-guias). É também o idioma dos títulos que `luna doc` acrescenta no terminal e no Markdown (`## Funções`). |
| `exclude` | lista de textos | `[]` | Módulos que o site deixa de fora. |
| `private` | booleano | `false` | `true` documenta também os itens privados. |
| `links` | tabela de URLs | `{}` | Os sites de outros projetos, por nome: `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | lista de caminhos | `["examples", "tests"]` | Onde o `luna doc` encontra as chamadas de cada função. |

Veja [Documente seu código](../guides/document.md).

### `[doc.theme]`

As cores do site. `[doc.theme]` define o tema claro e `[doc.theme.dark]` o escuro. Cada valor é uma cor como `#rgb`, `#rrggbb` ou `#rrggbbaa`. Um nome que não é informado mantém a cor do luna:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"
text = "#333333"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
text = "#f8f8f2"
keyword = "#bd93f9"
string = "#f1fa8c"
```

| Nome | O que colore |
|---|---|
| `background` | A página. |
| `text` | O texto. |
| `muted` | Texto secundário: as páginas da barra lateral, os rótulos. |
| `border` | As linhas e as bordas das caixas. |
| `accent` | Títulos e as assinaturas. |
| `accent_hover` | O destaque sob o ponteiro. |
| `link` | Todos os links, e a página atual da barra lateral. |
| `link_hover` | Um link sob o ponteiro. |
| `sidebar` | A barra lateral. |
| `sidebar_hover` | Uma página da barra lateral sob o ponteiro. |
| `card` | As caixas das funções e das tabelas. |
| `code` | Os blocos de código. |
| `inline_code` | Código dentro de uma frase. |
| `scrollbar` | As barras de rolagem. |
| `keyword` | Palavras-chave no código (`local`, `function`, `if`). |
| `string` | Textos no código. |
| `comment` | Comentários no código. |
| `number` | Números, `true`, `false` e `nil` no código. |
| `function` | Nomes de função no código, comandos no código de shell, chaves no TOML. |
| `type` | Tipos nas assinaturas e no código. |
| `operator` | Operadores no código. |
| `annotation` | As tags `---@` nos comentários Lua. |

A troca de claro para escuro feita pelo leitor continua funcionando: ela escolhe um dos dois temas.

## Erros no Luna.toml

O luna verifica o arquivo inteiro antes de rodar um comando. Cada problema é um erro com um código:

| Código | Problema | Exemplo de mensagem |
|---|---|---|
| `E0601` | O arquivo não é TOML válido. | `error[E0601]: missing right-bracket` |
| `E0602` | Uma tabela ou uma chave é desconhecida. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | Um valor tem o tipo errado ou está fora do intervalo. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | O nome do pacote não casa com o padrão. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | A versão não é `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | Um caminho sai do projeto ou não está limpo. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | As tarefas dependem umas das outras em círculo. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` nomeia uma tarefa que não existe. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | Uma tarefa tem `script` e `luna` ao mesmo tempo. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | Uma tarefa não tem nada para executar nem `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | O nome de uma tarefa não segue o padrão. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

As mensagens acima são copiadas de execuções do luna. Uma tabela `[package]` que falta dá `error[E0603]: Luna.toml: package: required table`.

## Veja também

- [O comando luna](cli.md): as flags que substituem estas configurações.
- [Variáveis de ambiente](environment.md): configurações que não pertencem a um projeto.
