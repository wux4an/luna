---
title: Variáveis de ambiente
order: 30
---

# Variáveis de ambiente

O luna lê as variáveis abaixo. Nenhuma é obrigatória. Cada linha indica os comandos que a leem.

## Cache

| Variável | Usada por | Significado |
|---|---|---|
| `LUNA_CACHE_DIR` | `luna build`, e os comandos que rodam o LuaLS | O diretório do cache. Tem prioridade. |
| `XDG_CACHE_HOME` | o mesmo | A base do cache: o cache fica em `$XDG_CACHE_HOME/luna`. Usada quando `LUNA_CACHE_DIR` não está definida. |
| `HOME` | o mesmo | A base do cache: o cache fica em `$HOME/.cache/luna`. Usada quando nenhuma das duas acima está definida. |
| `LUNA_OFFLINE` | `luna add`, `tidy`, `run`, `test` e `build` | Não vazia nem `0`: nunca usa a rede. Um arquivo fixado que não está no cache é o erro `E1207`. |

O cache guarda o runtime Lua compilado e os módulos de @std compilados que o `luna build` reaproveita. Ele também guarda os arquivos que o LuaLS precisa para `luna lint`, `luna fmt`, `luna doc` e `luna lsp`. Quando nenhuma das três variáveis está definida, esses comandos param com uma mensagem que cita `LUNA_CACHE_DIR` e `HOME`.

## Idioma

| Variável | Usada por | Significado |
|---|---|---|
| `LUNA_LANG` | todos os comandos | O idioma das mensagens e da ajuda: `en`, `es`, `pt`, `fr`, `it`, `ro` ou `ca`. |
| `LC_ALL`, `LC_MESSAGES`, `LANG` | todos os comandos | O idioma quando `LUNA_LANG` não está definida. Decide a primeira que estiver definida e não vazia. |

Por exemplo, `LUNA_LANG=es luna --help` imprime a ajuda em espanhol. O código não é traduzido: os nomes de comandos, flags e códigos de erro são os mesmos em todos os idiomas.

## Verificações

| Variável | Usada por | Significado |
|---|---|---|
| `LUNA_LINT` | `luna build`, `luna run`, `luna test` | `off`, `0`, `false` ou `no` desliga as verificações do linter nestes comandos: a recusa de um build, e a ajuda depois de uma falha. O `luna lint` continua rodando. |

## Logs

| Variável | Usada por | Significado |
|---|---|---|
| `LUNA_LOG` | [`@std.log`] | O nível mais baixo e os níveis de módulos nomeados: `LUNA_LOG=debug,db=warn`. Os níveis são `trace`, `debug`, `info`, `warn`, `error` e `off`. |
| `LUNA_LOG_FORMAT` | [`@std.log`] | `text` (o padrão) ou `json`. |

Estas variáveis têm prioridade sobre as opções que o programa passa para [`@std.log`]. Um programa só pode defini-las para si mesmo, assim a pessoa que o roda sempre pode ver mais.

## Cores do terminal

| Variável | Significado |
|---|---|
| `NO_COLOR` | Não vazia: sem cores. Veja [no-color.org](https://no-color.org). |
| `FORCE_COLOR` | Não vazia: cores mesmo quando a saída não é um terminal. `0` a `3` escolhem a profundidade: nenhuma, 16, 256 ou 16 milhões de cores. |
| `COLORTERM` | `truecolor` ou `24bit`: 16 milhões de cores. |
| `TERM` | `*-256color` dá 256 cores. `dumb` não dá nenhuma. |
| `COLORFGBG` | A cor de fundo, quando o terminal não a informa. |
| `COLUMNS` | A largura da ajuda, quando a saída não é um terminal. |

## Compilando o luna

| Variável | Usada por | Significado |
|---|---|---|
| `LUNA_JOBS` | `xmake` | O número de jobs paralelos no contêiner Docker que compila o luna. O padrão é `2`. |

## Definidas pelo luna

O luna define `LUNA_TRACE` para o seu próprio modo `--watch`, e a remove antes de um programa rodar. Não a defina você mesmo.

## Não lidas pelo luna

O luna nunca roda um programa que encontra no `PATH`. `luna build`, `luna lint` e `luna fmt` usam as ferramentas que vêm com o luna. Um programa pode encontrar e rodar programas do `PATH` com [`@std.process`].

## Veja também

- [O comando luna](cli.md): as flags de cada comando.
- [Luna.toml](toml.md): as configurações que um projeto guarda no seu próprio arquivo.
