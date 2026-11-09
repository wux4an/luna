---
title: Trabalhe com datas e fusos horários
order: 210
---

# Trabalhe com datas e fusos horários

[`@std.datetime`] analisa, formata e converte datas e horários, com os fusos horários do banco IANA que o luna inclui. [`@std.time`] fornece a hora atual e as durações de um programa. Uma data e hora com fuso mantém o seu fuso, então uma conversão para outro fuso dá o mesmo instante nesse fuso.

## Analise uma data e um horário

[`datetime.parse`] lê textos ISO 8601 e RFC 3339. Um texto sem deslocamento é uma data e hora local. Passe `zone` para dizer em qual fuso ele está:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

O deslocamento `-04:00` é o do horário de verão de Nova York nessa data. O luna o escolhe pelo fuso, e não pelo texto.

## Converta para outro fuso

`value:to_zone` retorna o mesmo instante em outro fuso. O resultado de `value:format` mostra o deslocamento desse fuso:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Formate com um layout

`value:format` recebe um layout, que é um texto de diretivas `strftime`, como `%Y`, `%m` e `%d`:

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

Para ler uma data em um layout, passe o layout a [`datetime.parse`] como `layout`:

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Some e compare

`value:add` avança uma data em anos, meses, semanas, dias, horas, minutos ou segundos. `value:diff` dá a diferença entre dois valores:

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

Quando o dia não existe no mês de destino, o resultado é o último dia desse mês. Somar um mês a 31 de janeiro de 2026 dá 28 de fevereiro de 2026.

## Leia um timestamp Unix

[`datetime.from_timestamp`] transforma os segundos desde 1970 em um valor em um fuso, e `value:timestamp` transforma um valor de volta em segundos:

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Escreva durações

[`time.format_duration`] escreve um número de segundos como texto, e [`time.parse_duration`] lê esse texto de volta:

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Obtenha a hora atual

[`time.now`] retorna a hora atual em segundos desde 1970, com fração. [`datetime.now`] retorna a data e hora atuais em um fuso. As duas mudam a cada chamada, então os testes as verificam em um intervalo, e não em um valor:

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## O que pode dar errado

- `nil`, uma mensagem e o código `invalid`: o texto não é uma data ou hora nas formas que [`datetime.parse`] aceita. Use `layout` para outras formas.
- Um nome de fuso desconhecido gera um erro. Confira a grafia em [`datetime.zones`].
- Um horário local que não existe, como 02:30 em 8 de março de 2026 em Nova York, avança para 03:30, com o deslocamento `-04:00`. Informe um fuso e confira o resultado quando os relógios mudam.

## Veja também

- [Leia arquivos de configuração](settings.md): datas em arquivos TOML e YAML.
- [`@std.time`]: o relógio e as durações de um programa.
