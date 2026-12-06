---
title: Un resum de registres
order: 30
---

# Un resum de registres

Al final tindràs un script que llegeix un registre d'accés web i escriu dos informes. Un és un fitxer CSV amb les peticions per hora i estat. L'altre és una taula HTML. L'script no necessita un projecte: l'executes amb `luna run`, i el pots compilar en un sol binari.

L'script fa servir [`@std.regex`] per llegir cada línia, [`@std.datetime`] per llegir la seva hora, [`@std.csv`] per al fitxer CSV, [`@std.template`] per a l'HTML i [`@std.fs`] per als fitxers.

## Fes un registre d'exemple

Desa aquest exemple com a `access.log`. Cada línia usa el Common Log Format que escriuen els servidors web. L'última línia no és una línia de registre, de manera que l'script la salta:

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

## Llegeix una línia

Una expressió regular troba les parts d'una línia. [`@std.regex`] compila el patró una sola vegada. `match` retorna les parts capturades, i `m[1]` és la primera. Una línia que no coincideix dona `nil`:

```lua
local regex = require("@std.regex")

local LINE = assert(regex.compile([=[^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)[^"]*" (\d{3}) (\d+|-)$]=]))
local m = LINE:match('203.0.113.5 - - [02/Nov/2026:09:14:03 +0000] "GET /index.html HTTP/1.1" 200 2326')
m[1] --> "203.0.113.5"
m[2] --> "02/Nov/2026:09:14:03 +0000"
m[5] --> "200"
LINE:match("not a log line") --> nil
```

## Llegeix l'hora

[`@std.datetime`] llegeix una hora amb el format del registre. `format` torna a escriure l'hora. L'informe agrupa les peticions per l'hora que dona `format`:

```lua
local datetime = require("@std.datetime")

local when = assert(datetime.parse("02/Nov/2026:09:14:03 +0000", { layout = "%d/%b/%Y:%H:%M:%S %z" }))
when:format("%Y-%m-%d %H:00") --> "2026-11-02 09:00"
```

Una data que no existeix, com `31/Feb`, dona `nil`, un missatge i el codi `invalid`.

## Escriu el CSV i l'HTML

[`@std.csv`] escriu les files, amb una línia de capçalera. Les seves línies acaben en CRLF, tal com demana la RFC 4180. [`@std.template`] escapa cada valor que escriu una etiqueta `<%= %>`, de manera que una línia de registre no pot posar HTML a l'informe:

```lua
local csv = require("@std.csv")
local template = require("@std.template")

csv.encode({ { hour = "2026-11-02 09:00", status = "200", count = 2 } }, { header = { "hour", "status", "count" } }) --> "hour,status,count\r\n2026-11-02 09:00,200,2\r\n"
template.render("<p><%= name %></p>", { name = "<b>Ana & Bo</b>" }) --> "<p>&lt;b&gt;Ana &amp; Bo&lt;/b&gt;</p>"
```

## L'script

Desa l'script complet com a `digest.lua`. Llegeix el fitxer que s'indica a la línia d'ordres, compta les peticions i escriu els informes:

```lua no-run
-- Compta les peticions d'un registre d'accessos web per hora i estat, i escriu
-- report.csv i report.html.
local csv = require("@std.csv")
local datetime = require("@std.datetime")
local fs = require("@std.fs")
local regex = require("@std.regex")
local template = require("@std.template")

-- Common Log Format: host, identitat, usuari, [temps], "mètode camí protocol", estat, mida.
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

L'script funciona en quatre passos:

- Llegeix cada línia, i compta com a saltades les línies que no coincideixen.
- Agrupa els estats per hora, en una taula de taules.
- Ordena les hores i els estats, de manera que els informes surten en el mateix ordre cada vegada.
- Escriu les files com a CSV, i les files com a taula HTML.

## Executa l'script

```sh
luna run digest.lua access.log
```

```text
7 lines, 1 skipped, 2 errors (4xx and 5xx)
6 rows in report.csv and report.html
```

Llegeix el fitxer CSV:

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

Llegeix el fitxer HTML:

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

## Compila un sol binari

Per executar l'script en una màquina sense luna, compila'l. El binari no necessita cap altre programa:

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

Següent: [Conceptes](../concepts/index.md), que expliquen per què luna funciona d'aquesta manera.
