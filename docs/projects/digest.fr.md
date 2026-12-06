---
title: Un résumé de journal
order: 30
---

# Un résumé de journal

À la fin, vous avez un script qui lit un journal d'accès web et écrit deux rapports. Le premier est un fichier CSV avec les requêtes par heure et par statut. Le second est une table HTML. Le script n'a besoin d'aucun projet : vous le lancez avec `luna run`, et vous pouvez le compiler en un seul binaire.

Le script utilise [`@std.regex`] pour lire chaque ligne, [`@std.datetime`] pour lire son heure, [`@std.csv`] pour le fichier CSV, [`@std.template`] pour le HTML et [`@std.fs`] pour les fichiers.

## Créer un journal d'exemple

Enregistrez cet exemple sous `access.log`. Chaque ligne utilise le Common Log Format que les serveurs web écrivent. La dernière ligne n'est pas une ligne de journal, donc le script la saute :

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

## Lire une ligne

Une expression régulière trouve les parties d'une ligne. [`@std.regex`] compile le motif une seule fois. `match` renvoie les parties capturées, et `m[1]` est la première. Une ligne qui ne correspond pas donne `nil` :

```lua
local regex = require("@std.regex")

local LINE = assert(regex.compile([=[^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)[^"]*" (\d{3}) (\d+|-)$]=]))
local m = LINE:match('203.0.113.5 - - [02/Nov/2026:09:14:03 +0000] "GET /index.html HTTP/1.1" 200 2326')
m[1] --> "203.0.113.5"
m[2] --> "02/Nov/2026:09:14:03 +0000"
m[5] --> "200"
LINE:match("not a log line") --> nil
```

## Lire l'heure

[`@std.datetime`] lit une heure avec le format du journal. `format` la réécrit. Le rapport regroupe les requêtes par l'heure que donne `format` :

```lua
local datetime = require("@std.datetime")

local when = assert(datetime.parse("02/Nov/2026:09:14:03 +0000", { layout = "%d/%b/%Y:%H:%M:%S %z" }))
when:format("%Y-%m-%d %H:00") --> "2026-11-02 09:00"
```

Une date qui n'existe pas, comme `31/Feb`, donne `nil`, un message et le code `invalid`.

## Écrire le CSV et le HTML

[`@std.csv`] écrit les lignes, avec une ligne d'en-tête. Ses lignes se terminent par CRLF, comme le demande la RFC 4180. [`@std.template`] échappe chaque valeur qu'écrit une balise `<%= %>`, donc une ligne de journal ne peut pas faire entrer du HTML dans le rapport :

```lua
local csv = require("@std.csv")
local template = require("@std.template")

csv.encode({ { hour = "2026-11-02 09:00", status = "200", count = 2 } }, { header = { "hour", "status", "count" } }) --> "hour,status,count\r\n2026-11-02 09:00,200,2\r\n"
template.render("<p><%= name %></p>", { name = "<b>Ana & Bo</b>" }) --> "<p>&lt;b&gt;Ana &amp; Bo&lt;/b&gt;</p>"
```

## Le script

Enregistrez le script complet sous `digest.lua`. Il lit le fichier nommé sur sa ligne de commande, compte les requêtes et écrit les rapports :

```lua no-run
-- Compte les requêtes d'un journal d'accès web par heure et par statut, et écrit
-- report.csv et report.html.
local csv = require("@std.csv")
local datetime = require("@std.datetime")
local fs = require("@std.fs")
local regex = require("@std.regex")
local template = require("@std.template")

-- Common Log Format : hôte, identité, utilisateur, [date], « méthode chemin protocole », statut, taille.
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

Le script fonctionne en quatre étapes :

- Il lit chaque ligne, et compte comme ignorées les lignes qui ne correspondent pas.
- Il regroupe les statuts par heure, dans une table de tables.
- Il trie les heures et les statuts, pour que les rapports suivent toujours le même ordre.
- Il écrit les lignes en CSV, et les lignes en table HTML.

## Lancer le script

```sh
luna run digest.lua access.log
```

```text
7 lines, 1 skipped, 2 errors (4xx and 5xx)
6 rows in report.csv and report.html
```

Lisez le fichier CSV :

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

Lisez le fichier HTML :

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

## Compiler un seul binaire

Pour lancer le script sur une machine sans luna, compilez-le. Le binaire n'a besoin d'aucun autre programme :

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

Suite : [Concepts](../concepts/index.md), qui expliquent pourquoi luna fonctionne ainsi.
