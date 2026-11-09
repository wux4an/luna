---
title: Analizează text
order: 200
---

# Analizează text

Luna are patru unelte pentru potrivirea textului, și fiecare se potrivește altei sarcini. Funcțiile de șir din Lua potrivesc tipare simple. [`@std.pattern`] potrivește globuri de nume de fișiere. [`@std.regex`] rulează expresii regulate cu PCRE2. [`@std.peg`] construiește parsere din reguli. Pentru date într-un format cunoscut, [`@std.csv`] și [`@std.markdown`] analizează documente întregi. Acest ghid arată fiecare dintre ele cu un exemplu scurt.

## Potrivește tipare simple cu funcții de șir

`string.match` și `string.gsub` din Lua citesc un tipar simplu. Un tipar Lua nu este o expresie regulată: nu are alternative, iar `%` escapează caracterele lui speciale:

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Folosește funcțiile Lua pentru forme scurte și fixe, cum ar fi o cheie și o valoare. Folosește [`@std.regex`] pentru alternative, părți opționale și clase Unicode.

## Potrivește nume de fișiere cu globuri

[`pattern.match`] spune dacă o cale se potrivește cu un glob. `*` potrivește orice caractere dintr-un nume, `**` potrivește oricâte directoare, iar `{a,b}` potrivește una dintre alternative:

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] păstrează din listă numele care se potrivesc. Aceleași reguli de glob se aplică la [`fs.glob`] și la [`@std.embed`].

## Caută text cu o expresie regulată

[`regex.test`] spune dacă un tipar se potrivește. [`regex.match`] returnează prima potrivire. Indexul `0` conține întreaga potrivire, grupurile sunt la `1` și mai departe, iar un grup numit este disponibil și sub numele lui:

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] analizează un tipar o singură dată și returnează un obiect cu aceleași metode. Păstrează obiectul când un program folosește tiparul de multe ori. [`regex.gsub`] înlocuiește potrivirile, iar înlocuitorul poate fi o funcție care primește fiecare potrivire:

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Construiește un parser din reguli

[`@std.peg`] este LPeg, o bibliotecă de expresii de parsare. O regulă este o valoare, iar regulile se combină cu `*` (în secvență), `+` (ca alegere) și `^` (ca repetiție). `peg.C` capturează textul pe care îl potrivește o regulă:

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Citește CSV

[`csv.decode`] returnează rândurile unui text CSV ca liste. Cu `header = true`, primul rând numește câmpurile, iar fiecare rând este un tabel cu aceste nume:

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] face operația inversă. Pune ghilimele pe un câmp care conține o virgulă, o ghilimea sau o linie nouă.

## Citește Markdown

[`markdown.to_html`] convertește Markdown în HTML. [`markdown.parse`] returnează un arbore de sintaxă, pe care îl poți modifica înainte să îl randezi:

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## Ce poate merge greșit

- Un tipar Lua pe care îl credeai o expresie regulată potrivește mai puțin decât vrei. Treci la [`@std.regex`].
- [`regex.match`] ridică o eroare pentru un tipar invalid când apelezi funcția modulului. Compilează tiparul cu [`regex.compile`] ca să îl verifici întâi și citește mesajul.
- Un câmp cu ghilimele care nu este închis dă `nil`, un mesaj și codul `invalid`. Într-un câmp cu ghilimele, o ghilimea se scrie dublu, ca în `"say ""hi"""`.

## Vezi și

- [Citește fișierele de configurare](settings.md): formatele structurate pe care le citește luna.
- [Randează text și HTML](templates.md): direcția inversă, de la date la text.
