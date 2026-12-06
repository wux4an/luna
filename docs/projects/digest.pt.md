---
title: Um resumo de logs
order: 30
---

# Um resumo de logs

Ao final, você terá um script que lê um log de acesso web e grava dois relatórios. Um é um arquivo CSV com as requisições por hora e status. O outro é uma tabela HTML. O script não precisa de projeto: você o executa com `luna run`, e pode gerá-lo em um só binário.

O script usa [`@std.regex`] para ler cada linha, [`@std.datetime`] para ler o horário, [`@std.csv`] para o arquivo CSV, [`@std.template`] para o HTML e [`@std.fs`] para os arquivos.

## Criar um log de exemplo

Salve este exemplo como `access.log`. Cada linha usa o Common Log Format que os servidores web gravam. A última linha não é uma linha de log, então o script a ignora:

```sh
cat > access.log <<'EOF'
203.0.113.5 - - [02/Nov/2026:09:14:03 +0000] "GET /index.html HTTP/1.1" 200 2326
203.0.113.9 - - [02/Nov/2026:09:20:41 +0000] "GET /missing HTTP/1.1" 404 512
198.51.100.2 - - [02/Nov/2026:10:02:15 +0000] "POST /api/links HTTP/1.1" 201 88
198.51.100.2 - - [02/Nov/2026:10:02:16 +0000] "GET /r/abc123 HTTP/1.1" 302 -
203.0.113.5 - - [02/Nov/2026:10:45:00 +0000] "GET /style.css HTTP/1.1" 200 1290
198.51.100.7 - - [02/Nov/2026:10:51:12 +0000] "GET /api/links HTTP/1.1" 500 97
not a log line
EOF
```

## Ler uma linha

Uma expressão regular encontra as partes de uma linha. O [`@std.regex`] compila o padrão uma vez. `match` retorna as partes capturadas, e `m[1]` é a primeira delas. Uma linha que não casa dá `nil`:

```lua
local regex = require("@std.regex")

local LINE = assert(regex.compile([=[^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)[^"]*" (\d{3}) (\d+|-)$]=]))
local m = LINE:match('203.0.113.5 - - [02/Nov/2026:09:14:03 +0000] "GET /index.html HTTP/1.1" 200 2326')
m[1] --> "203.0.113.5"
m[2] --> "02/Nov/2026:09:14:03 +0000"
m[5] --> "200"
LINE:match("not a log line") --> nil
```

## Ler o horário

O [`@std.datetime`] lê um horário com o formato do log. `format` escreve o horário de novo. O relatório agrupa as requisições pela hora que o `format` devolve:

```lua
local datetime = require("@std.datetime")

local when = assert(datetime.parse("02/Nov/2026:09:14:03 +0000", { layout = "%d/%b/%Y:%H:%M:%S %z" }))
when:format("%Y-%m-%d %H:00") --> "2026-11-02 09:00"
```

Uma data que não existe, como `31/Feb`, dá `nil`, uma mensagem e o código `invalid`.

## Escrever o CSV e o HTML

O [`@std.csv`] escreve as linhas, com uma linha de cabeçalho. As linhas terminam em CRLF, como pede a RFC 4180. O [`@std.template`] escapa cada valor que uma tag `<%= %>` escreve, então uma linha de log não consegue colocar HTML no relatório:

```lua
local csv = require("@std.csv")
local template = require("@std.template")

csv.encode({ { hour = "2026-11-02 09:00", status = "200", count = 2 } }, { header = { "hour", "status", "count" } }) --> "hour,status,count\r\n2026-11-02 09:00,200,2\r\n"
template.render("<p><%= name %></p>", { name = "<b>Ana & Bo</b>" }) --> "<p>&lt;b&gt;Ana &amp; Bo&lt;/b&gt;</p>"
```

## O script

Salve o script inteiro como `digest.lua`. Ele lê o arquivo indicado na linha de comando, conta as requisições e grava os relatórios:

```lua no-run
-- Conta as requisições de um log de acesso web por hora e status, e grava
-- report.csv e report.html.
local csv = require("@std.csv")
local datetime = require("@std.datetime")
local fs = require("@std.fs")
local regex = require("@std.regex")
local template = require("@std.template")

-- Common Log Format: host, identidade, usuário, [time], "method path protocol", status, tamanho.
local LINE = assert(regex.compile([=[^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)[^"]*" (\d{3}) (\d+|-)$]=]))

local path = assert(arg[1], "usage: luna run digest.lua <access.log>")
local counts = {}
local total, skipped, errors = 0, 0, 0

for line in assert(fs.lines(path)) do
  total = total + 1
  local m = LINE:match(line)
  local status = m and m[5]
  local when = m and datetime.parse(m[2], { layout = "%d/%b/%Y:%H:%M:%S %z" })
  if not status or not when then
    skipped = skipped + 1
  else
    local hour = when:format("%Y-%m-%d %H:00")
    local by_status = counts[hour] or {}
    counts[hour] = by_status
    by_status[status] = (by_status[status] or 0) + 1
    if tonumber(status) >= 400 then errors = errors + 1 end
  end
end

local hours = {}
for hour in pairs(counts) do hours[#hours + 1] = hour end
table.sort(hours)

local rows = {}
for _, hour in ipairs(hours) do
  local statuses = {}
  for status in pairs(counts[hour]) do statuses[#statuses + 1] = status end
  table.sort(statuses)
  for _, status in ipairs(statuses) do
    rows[#rows + 1] = { hour = hour, status = status, count = counts[hour][status] }
  end
end

assert(fs.write("report.csv", csv.encode(rows, { header = { "hour", "status", "count" } })))
assert(fs.write("report.html", assert(template.render([[
<h1>Requests per hour</h1>
<table>
<% for _, row in ipairs(rows) do %>  <tr><td><%= row.hour %></td><td><%= row.status %></td><td><%= row.count %></td></tr>
<% end %></table>
]], { rows = rows }))))

print(("%d lines, %d skipped, %d errors (4xx and 5xx)"):format(total, skipped, errors))
print(("%d rows in report.csv and report.html"):format(#rows))
```

O script funciona em quatro etapas:

- Lê cada linha, e conta como ignoradas as linhas que não casam.
- Agrupa os status por hora, em uma tabela de tabelas.
- Ordena as horas e os status, para que os relatórios saiam sempre na mesma ordem.
- Grava as linhas como CSV, e as linhas como uma tabela HTML.

## Executar o script

```sh
luna run digest.lua access.log
```

```text
7 lines, 1 skipped, 2 errors (4xx and 5xx)
6 rows in report.csv and report.html
```

Leia o arquivo CSV:

```sh
cat report.csv
```

```text
hour,status,count
2026-11-02 09:00,200,1
2026-11-02 09:00,404,1
2026-11-02 10:00,200,1
2026-11-02 10:00,201,1
2026-11-02 10:00,302,1
2026-11-02 10:00,500,1
```

Leia o arquivo HTML:

```sh
cat report.html
```

```text
<h1>Requests per hour</h1>
<table>
  <tr><td>2026-11-02 09:00</td><td>200</td><td>1</td></tr>
  <tr><td>2026-11-02 09:00</td><td>404</td><td>1</td></tr>
  <tr><td>2026-11-02 10:00</td><td>200</td><td>1</td></tr>
  <tr><td>2026-11-02 10:00</td><td>201</td><td>1</td></tr>
  <tr><td>2026-11-02 10:00</td><td>302</td><td>1</td></tr>
  <tr><td>2026-11-02 10:00</td><td>500</td><td>1</td></tr>
</table>
```

## Gerar um só binário

Para executar o script em uma máquina sem o luna, gere um binário. O binário não precisa de nenhum outro programa:

```sh
luna build digest.lua -o digest
./digest access.log
```

```text
☾ luna build  digest.lua · speed · linux/amd64
  ✓ resolve     lua: digest.lua + 0 modules · @std: csv, datetime, env, fs, path, regex, template, template.internal.translate, time
  ✓ compile     3 objects
  ✓ link        1.4 MB
● built digest in 1.9 s
  digest   1.4 MB
7 lines, 1 skipped, 2 errors (4xx and 5xx)
6 rows in report.csv and report.html
```

Próximo passo: [Conceitos](../concepts/index.md), que explicam por que o luna funciona assim.
