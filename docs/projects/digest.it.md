---
title: Un riepilogo di log
order: 30
---

# Un riepilogo di log

Alla fine avrai uno script che legge un log di accessi web e scrive due rapporti. Uno è un file CSV con le richieste per ora e per stato. L'altro è una tabella HTML. Lo script non ha bisogno di un progetto: lo esegui con `luna run`, e puoi compilarlo in un solo binario.

Lo script usa [`@std.regex`] per leggere ogni riga, [`@std.datetime`] per leggere il suo orario, [`@std.csv`] per il file CSV, [`@std.template`] per l'HTML e [`@std.fs`] per i file.

## Crea un log di esempio

Salva questo esempio come `access.log`. Ogni riga usa il Common Log Format che scrivono i server web. L'ultima riga non è una riga di log, quindi lo script la salta:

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

## Leggi una riga

Un'espressione regolare trova le parti di una riga. [`@std.regex`] compila il pattern una sola volta. `match` restituisce le parti catturate, e `m[1]` è la prima di esse. Una riga che non corrisponde dà `nil`:

```lua
local regex = require("@std.regex")

local LINE = assert(regex.compile([=[^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)[^"]*" (\d{3}) (\d+|-)$]=]))
local m = LINE:match('203.0.113.5 - - [02/Nov/2026:09:14:03 +0000] "GET /index.html HTTP/1.1" 200 2326')
m[1] --> "203.0.113.5"
m[2] --> "02/Nov/2026:09:14:03 +0000"
m[5] --> "200"
LINE:match("not a log line") --> nil
```

## Leggi l'orario

[`@std.datetime`] legge un orario con il formato del log. `format` lo riscrive. Il rapporto raggruppa le richieste per l'ora che restituisce `format`:

```lua
local datetime = require("@std.datetime")

local when = assert(datetime.parse("02/Nov/2026:09:14:03 +0000", { layout = "%d/%b/%Y:%H:%M:%S %z" }))
when:format("%Y-%m-%d %H:00") --> "2026-11-02 09:00"
```

Una data che non esiste, come `31/Feb`, dà `nil`, un messaggio e il codice `invalid`.

## Scrivi il CSV e l'HTML

[`@std.csv`] scrive le righe, con una riga di intestazione. Le sue righe finiscono con CRLF, come chiede RFC 4180. [`@std.template`] fa l'escape di ogni valore che scrive un tag `<%= %>`, quindi una riga di log non può inserire HTML nel rapporto:

```lua
local csv = require("@std.csv")
local template = require("@std.template")

csv.encode({ { hour = "2026-11-02 09:00", status = "200", count = 2 } }, { header = { "hour", "status", "count" } }) --> "hour,status,count\r\n2026-11-02 09:00,200,2\r\n"
template.render("<p><%= name %></p>", { name = "<b>Ana & Bo</b>" }) --> "<p>&lt;b&gt;Ana &amp; Bo&lt;/b&gt;</p>"
```

## Lo script

Salva lo script completo come `digest.lua`. Legge il file indicato nella riga di comando, conta le richieste e scrive i rapporti:

```lua no-run
-- Conta le richieste di un log di accesso web per ora e per stato, e scrive
-- report.csv e report.html.
local csv = require("@std.csv")
local datetime = require("@std.datetime")
local fs = require("@std.fs")
local regex = require("@std.regex")
local template = require("@std.template")

-- Common Log Format: host, identity, user, [time], "method path protocol", status, size.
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

Lo script funziona in quattro passi:

- Legge ogni riga, e conta come saltate le righe che non corrispondono.
- Raggruppa gli stati per ora, in una tabella di tabelle.
- Ordina le ore e gli stati, così i rapporti hanno lo stesso ordine ogni volta.
- Scrive le righe come CSV, e le righe come tabella HTML.

## Esegui lo script

```sh
luna run digest.lua access.log
```

```text
7 lines, 1 skipped, 2 errors (4xx and 5xx)
6 rows in report.csv and report.html
```

Leggi il file CSV:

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

Leggi il file HTML:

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

## Compila un solo binario

Per eseguire lo script su una macchina senza luna, compilalo. Il binario non ha bisogno di nessun altro programma:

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

Avanti: [Concetti](../concepts/index.md), che spiegano perché luna funziona in questo modo.
