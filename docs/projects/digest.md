---
title: A log digest
order: 30
---

# A log digest

By the end you have a script that reads a web access log and writes two reports. One is a CSV file with the requests per hour and status. The other is an HTML table. The script needs no project: you run it with `luna run`, and you can build it into one binary.

The script uses [`@std.regex`] to read each line, [`@std.datetime`] to read its time, [`@std.csv`] for the CSV file, [`@std.template`] for the HTML and [`@std.fs`] for the files.

## Make a sample log

Save this sample as `access.log`. Each line uses the Common Log Format that web servers write. The last line is not a log line, so the script skips it:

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

## Read one line

A regular expression finds the parts of a line. [`@std.regex`] compiles the pattern once. `match` returns the captured parts, and `m[1]` is the first of them. A line that does not match gives `nil`:

```lua
local regex = require("@std.regex")

local LINE = assert(regex.compile([=[^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)[^"]*" (\d{3}) (\d+|-)$]=]))
local m = LINE:match('203.0.113.5 - - [02/Nov/2026:09:14:03 +0000] "GET /index.html HTTP/1.1" 200 2326')
m[1] --> "203.0.113.5"
m[2] --> "02/Nov/2026:09:14:03 +0000"
m[5] --> "200"
LINE:match("not a log line") --> nil
```

## Read the time

[`@std.datetime`] reads a time with the layout of the log. `format` writes the time again. The report groups requests by the hour that `format` gives:

```lua
local datetime = require("@std.datetime")

local when = assert(datetime.parse("02/Nov/2026:09:14:03 +0000", { layout = "%d/%b/%Y:%H:%M:%S %z" }))
when:format("%Y-%m-%d %H:00") --> "2026-11-02 09:00"
```

A date that does not exist, such as `31/Feb`, gives `nil`, a message and the code `invalid`.

## Write the CSV and the HTML

[`@std.csv`] writes the rows, with a header line. Its lines end in CRLF, as RFC 4180 asks. [`@std.template`] escapes every value that a `<%= %>` tag writes, so a log line cannot put HTML into the report:

```lua
local csv = require("@std.csv")
local template = require("@std.template")

csv.encode({ { hour = "2026-11-02 09:00", status = "200", count = 2 } }, { header = { "hour", "status", "count" } }) --> "hour,status,count\r\n2026-11-02 09:00,200,2\r\n"
template.render("<p><%= name %></p>", { name = "<b>Ana & Bo</b>" }) --> "<p>&lt;b&gt;Ana &amp; Bo&lt;/b&gt;</p>"
```

## The script

Save the whole script as `digest.lua`. It reads the file named on its command line, counts the requests and writes the reports:

```lua no-run
-- Counts the requests of a web access log per hour and status, and writes
-- report.csv and report.html.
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

The script works in four steps:

- It reads each line, and counts the lines that do not match as skipped.
- It groups the statuses by hour, in a table of tables.
- It sorts the hours and the statuses, so the reports are in the same order every time.
- It writes the rows as CSV, and the rows as an HTML table.

## Run the script

```sh
luna run digest.lua access.log
```

```text
7 lines, 1 skipped, 2 errors (4xx and 5xx)
6 rows in report.csv and report.html
```

Read the CSV file:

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

Read the HTML file:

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

## Build one binary

To run the script on a machine without luna, build it. The binary needs no other program:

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

Next: [Concepts](../concepts/index.md), which explain why luna works this way.
