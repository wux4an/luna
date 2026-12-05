---
title: Luna.toml
order: 20
---

# Luna.toml

`Luna.toml` marchează un proiect. Luna îl citește din cel mai apropiat director care îl conține, întâi directorul curent și apoi fiecare director părinte. Fișierul are șapte tabele: `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` și `[doc]`. Fiecare tabel și fiecare cheie sunt opționale, în afară de `[package]`, cu `name` și `version`. Tabelele și cheile necunoscute sunt erori.

Un fișier complet, cu valorile implicite scrise:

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

Pachetul este obligatoriu. Numele lui este numele proiectului și al binarului.

| Cheie | Tip | Implicit | Înseamnă |
|---|---|---|---|
| `name` | șir | obligatoriu | Numele pachetului: `[a-z][a-z0-9_-]*`, cel mult 64 de caractere. |
| `version` | șir | obligatoriu | `MAJOR.MINOR.PATCH`, de exemplu `0.1.0`, cu un sufix opțional `-` sau `+`. |
| `description` | șir | niciunul | O propoziție despre proiect. |
| `modules` | șir | `"src"` | Unde sunt modulele unui proiect bibliotecă, pentru proiectele care depind de el. |

## `[build]`

Setările lui `luna build` în modul proiect. Opțiunile lui `luna build` le înlocuiesc.

| Cheie | Tip | Implicit | Înseamnă |
|---|---|---|---|
| `entry` | cale sau `false` | `src/main.lua` | Scriptul de intrare al programului. `false` înseamnă că nu există program: rulează doar scriptul de compilare. |
| `output` | cale | `dist` | Directorul binarelor. |
| `optimize` | `speed`, `size` sau `debug` | `speed` | Pentru ce este optimizat binarul. Vezi [Ținte și moduri de optimizare](targets.md). |
| `targets` | listă de șiruri | `[]` | Țintele pentru care se compilează, de exemplu `"linux/arm64"`. O listă goală înseamnă această mașină. |
| `script` | cale sau `false` | `build.lua` | Scriptul de compilare, rulat înainte de compilare. `false` nu rulează niciunul. Vezi [Rulează cod înainte de compilare](../guides/build-script.md). |
| `allow` | listă de șiruri | `[]` | Permisiuni pe care scriptul le are fără să întrebe: `net`, `run:<nume>`, `env:<NUME>` și `read:<cale>`. |

O cale este relativă la proiect și nu poate conține componentele `.` sau `..`.

## `[test]`

Setările lui `luna test`.

| Cheie | Tip | Implicit | Înseamnă |
|---|---|---|---|
| `paths` | listă de căi | `["tests", "src"]` | Unde caută `luna test` fișierele de test. |
| `timeout` | număr întreg de secunde | `60` | Limita de timp pentru fiecare fișier de test. `0` înseamnă fără limită. |
| `jobs` | număr întreg | `0` | Fișierele de test care rulează în același timp. `0` înseamnă unul pe nucleu. |

## `[tasks]`

Lucrările proiectului, rulate de `luna task`. Fiecare sarcină este un tabel numit după cheia lui: `[tasks.gen]`. Vezi [Rulează sarcinile unui proiect](../guides/project-tasks.md).

| Cheie | Tip | Implicit | Înseamnă |
|---|---|---|---|
| `desc` | șir | niciunul | O linie pe care `luna task` o arată în listă. |
| `script` | cale | niciunul | Un fișier Lua, rulat ca `luna run <fișier>` din rădăcina proiectului. |
| `luna` | listă de șiruri | niciunul | Argumentele lui luna însuși: `["test", "--filter", "fs"]` rulează `luna test --filter fs`. Nu poate fi gol. |
| `depends` | listă de nume | niciunul | Sarcinile care rulează înaintea acesteia, în ordinea scrisă. |
| `env` | tabel de șiruri | niciunul | Variabile adăugate la mediul sarcinii. |

```toml
[tasks.check]
desc = "Tot ce trebuie rulat înainte de un commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- Un nume respectă `[a-z0-9][a-z0-9_:-]*` și are cel mult 64 de caractere.
- O sarcină are cel mult una dintre cheile `script` și `luna`. O sarcină fără niciuna este un grup și are nevoie de `depends`.
- Fiecare nume din `depends` este o sarcină, iar niciun lanț de `depends` nu se întoarce la propria sarcină.
- Calea din `script` este relativă la proiect și urmează regulile căilor de mai sus. Fișierul poate lipsi când se încarcă `Luna.toml`: `luna task` îl verifică când sarcina urmează să ruleze.
- Luna verifică `[tasks]` de fiecare dată când încarcă `Luna.toml`, pentru orice comandă.

## `[dependencies]`

Bibliotecile pe care le folosește proiectul (vezi [Folosește bibliotecile altora](../guides/dependencies.md)). O cheie este numele unei dependențe: `<gazdă>/<cale>`, calea unui depozit git. O valoare este un șir de cerință sau un tabel cu exact una dintre `version` și `commit`. luna add scrie acest tabel, sortat, și păstrează comentariile de pe liniile lui; restul fișierului rămâne cum este. `Luna.lock` fixează fișierele exacte.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

O cerință git `v1.2.0` înseamnă `>= 1.2.0, < 2.0.0` (`0.x`: sub următoarea minoră). Un nume greșit este `E1201`, o valoare greșită `E0603`.

## `[lint]`

Setările lui `luna lint` și ale verificărilor pe care `luna build`, `luna run` și `luna test` le fac cu el.

| Cheie | Tip | Implicit | Înseamnă |
|---|---|---|---|
| `enabled` | boolean | `true` | `false` oprește verificările pe care le fac `luna build`, `luna run` și `luna test`. `luna lint` rulează în continuare. |
| `exclude` | listă de șiruri | `[]` | Tipare glob ale fișierelor pe care linterul le sare. |
| `globals` | listă de șiruri | `[]` | Nume globale care sunt definite, de exemplu `"love"`. |
| `levels` | tabel | `{}` | Nivelul fiecărui lint, după cod, după nume sau după grup. Vezi mai jos. |

Nivelurile sunt `"allow"`, `"warn"` sau `"deny"`. Un grup este unul din `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` și `doc`. Un cod sau un nume este un singur lint, de exemplu `L3005` sau `redundant-return`:

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

Linia de comandă schimbă aceste niveluri pentru o singură rulare: `-W`, `-A` și `-D` în [Verifică-ți codul](../guides/lint.md).

## `[fmt]`

Setările lui `luna fmt`. Fiecare cheie este o opțiune a formatorului, cu numele ei. Implicit este stilul lui luna: două spații, linii de 120 de coloane și ghilimele duble. `exclude` este o listă de tipare glob ale fișierelor pe care `luna fmt` le sare. `sort_requires` (`true` sau `false`, implicit `true`) sortează blocul de la început al liniilor `local x = require("module")` după modul.

| Opțiune | Valori | Implicit |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | un număr întreg, 1 până la 10000 | `2` |
| `tab_width` | un număr întreg, 1 până la 10000 | `2` |
| `continuation_indent` | un număr întreg, 1 până la 10000 | `2` |
| `max_line_length` | un număr întreg, 1 până la 10000 | `120` |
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
| `space_before_inline_comment` | `keep` sau un număr de spații | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` sau `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

De exemplu, ca să folosești tab-uri și 100 de coloane:

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

Vezi [Formatează-ți codul](../guides/format.md) ca să afli cum se aplică opțiunile.

## `[doc]`

Setările lui `luna doc`: site-ul pe care îl generează și unde se leagă numele lui.

| Cheie | Tip | Implicit | Înseamnă |
|---|---|---|---|
| `output` | cale | `dist/doc` | Directorul site-ului. |
| `title` | șir | numele pachetului | Titlul site-ului. |
| `logo` | cale | niciunul | O imagine din bara de sus. Este și iconița, dacă `favicon` nu e setat. |
| `favicon` | cale | niciunul | Iconița site-ului. |
| `accent` | `#rrggbb` | niciunul | Culoarea de accent. Culorile deschise și cele întunecate se derivă din ea. |
| `theme` | tabel | niciunul | Culorile site-ului, după nume: vezi [`[doc.theme]`](#doctheme). |
| `css` | cale | niciunul | O foaie de stil adăugată după cea a lui luna. |
| `fonts` | `luna` sau `system` | `luna` | Fonturile site-ului. |
| `guides` | cale | `docs` | Directorul paginilor de ghid. |
| `source` | șir | niciunul | Un URL cu `{path}` și `{line}` pentru legăturile „source”. |
| `std_url` | șir | niciunul | Unde se leagă numele din @std. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` sau `ca` | `en` | Limba interfeței site-ului și a ghidurilor. Traducerile ghidurilor (`name.es.md`) se generează în `es/`: vezi [Traduce ghidurile](../guides/document.md#traduce-ghidurile). Este și limba titlurilor pe care `luna doc` le adaugă în terminal și în Markdown (`## Funcții`). |
| `exclude` | listă de șiruri | `[]` | Modulele pe care site-ul le lasă afară. |
| `private` | boolean | `false` | `true` documentează și elementele private. |
| `links` | tabel de URL-uri | `{}` | Site-urile altor proiecte, după nume: `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | listă de căi | `["examples", "tests"]` | Unde găsește `luna doc` apelurile fiecărei funcții. |

Vezi [Documentează-ți codul](../guides/document.md).

### `[doc.theme]`

Culorile site-ului. `[doc.theme]` setează tema deschisă, iar `[doc.theme.dark]` pe cea întunecată. Fiecare valoare este o culoare ca `#rgb`, `#rrggbb` sau `#rrggbbaa`. Un nume care lipsește păstrează culoarea lui luna:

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

| Nume | Ce colorează |
|---|---|
| `background` | Pagina. |
| `text` | Textul. |
| `muted` | Textul secundar: paginile din bara laterală, etichetele. |
| `border` | Liniile și marginile casetelor. |
| `accent` | Titlurile și semnăturile. |
| `accent_hover` | Accentul sub cursor. |
| `link` | Fiecare legătură, și pagina curentă din bara laterală. |
| `link_hover` | O legătură sub cursor. |
| `sidebar` | Bara laterală. |
| `sidebar_hover` | O pagină din bara laterală sub cursor. |
| `card` | Casetele funcțiilor și ale tabelelor. |
| `code` | Blocurile de cod. |
| `inline_code` | Cod în interiorul unei propoziții. |
| `scrollbar` | Barele de derulare. |
| `keyword` | Cuvintele cheie din cod (`local`, `function`, `if`). |
| `string` | Șirurile din cod. |
| `comment` | Comentariile din cod. |
| `number` | Numerele, `true`, `false` și `nil` din cod. |
| `function` | Numele de funcții din cod, comenzile din codul shell, cheile din TOML. |
| `type` | Tipurile din semnături și din cod. |
| `operator` | Operatorii din cod. |
| `annotation` | Etichetele `---@` din comentariile Lua. |

Comutatorul cititorului între tema deschisă și cea întunecată rămâne activ: el alege una din cele două teme.

## Erori în Luna.toml

Luna verifică tot fișierul înainte să ruleze o comandă. Fiecare problemă este o eroare cu un cod:

| Cod | Problemă | Exemplu de mesaj |
|---|---|---|
| `E0601` | Fișierul nu este TOML valid. | `error[E0601]: missing right-bracket` |
| `E0602` | Un tabel sau o cheie este necunoscut. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | O valoare are tipul greșit sau este în afara intervalului. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | Numele pachetului nu se potrivește cu tiparul. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | Versiunea nu este `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | O cale iese din proiect sau nu este curată. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | Sarcinile depind una de alta în cerc. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` numește o sarcină care nu există. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | O sarcină are și `script`, și `luna`. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | O sarcină nu are nimic de rulat și niciun `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | Numele unei sarcini nu respectă tiparul. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

Mesajele de mai sus sunt copiate din rulări ale lui luna. Un tabel `[package]` care lipsește dă `error[E0603]: Luna.toml: package: required table`.

## Vezi și

- [Comanda luna](cli.md): opțiunile care înlocuiesc aceste setări.
- [Variabile de mediu](environment.md): setări care nu aparțin unui proiect.
