---
title: Organizează și filtrează testele
order: 20
---

# Organizează și filtrează testele

`luna test` găsește fișierele de test ale unui proiect, rulează fiecare într-un proces propriu și afișează rezultatele. Acest ghid arată cum dai nume fișierelor, cum grupezi testele, cum rulezi unele dintre ele și cum setezi limitele.

## Dă nume fișierelor de test

Dă unui fișier de test numele `test_*.lua` sau `*_test.lua`. Într-un director, `luna test` găsește aceste fișiere la orice adâncime, cu excepția directoarelor ascunse. Într-un proiect, caută implicit în `tests` și `src`. Cheia `[test] paths` din `Luna.toml` schimbă lista aceasta.

Un fișier pe care îl dai în linia de comandă rulează, indiferent de nume:

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Scrie un test

Un fișier de test cere [`@std.test`] și apelează `test` cu un nume și o funcție. În interiorul funcției, `test.eq` compară două valori, în profunzime. Eșuează când diferă:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Rularea fișierului afișează o linie pentru fiecare test:

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Grupează testele cu describe

[`test.describe`] grupează teste sub un nume. Numele fiecărui test devine `group > test`, iar filtrul folosește acest nume complet. Un grup poate conține grupuri. [`test.before_each`] rulează funcția sa înainte de fiecare test al grupului, iar [`test.after_each`] rulează una după fiecare:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
  local name
  test.before_each(function() name = "Luna" end)

  test("says hello", function()
    test.eq(greet.hello(name), "Hello, Luna!")
  end)
end)
```

## Rulează un test pentru fiecare caz

[`test.each`] creează câte un test pentru fiecare caz dintr-o listă. Un caz este un tabel. Câmpul `name` îi dă numele testului. Fără nume, testul se numește `case 1`, `case 2` și așa mai departe:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.each({
  { name = "Ada", want = "Hello, Ada!" },
  { name = "Bo", want = "Hello, Bo!" },
}, function(case)
  test.eq(greet.hello(case.name), case.want)
end)
```

## Sari peste un test sau marchează-l ca todo

[`test.skip`] păstrează un test în fișier fără să îl ruleze. [`test.todo`] numește un test pe care încă trebuie să îl scrii. Ambele sunt raportate, și niciuna nu face rularea să eșueze. [`test.only`] rulează doar testele marcate cu el și sare peste celelalte din fișier. Scoate `only` înainte să faci commit.

```text
tests/features_test.lua (0.08 s)
  ✓ greet > says hello
  ✓ greet > Ada
  ✓ greet > Bo
  - greet > needs a terminal (skipped)
  - greet > greets in Spanish (todo)
  ✗ errors > raises on a number
      tests/features_test.lua:21: expected an error

failures:
  tests/features_test.lua › errors > raises on a number
      tests/features_test.lua:21: expected an error
      = help: found by the linter: L1003 param-type-mismatch: Cannot assign `integer` to parameter `string`.
  = note: `luna --explain E0801`

4 test(s) in 1 file(s): 3 passed, 1 failed, 1 skipped, 1 todo (5.3 s)
```

Testul care eșuează în această ieșire este `errors > raises on a number`. Funcția lui nu ridică o eroare, deci [`test.raises`] eșuează. Linterul adaugă linia `help:` pentru că apelul trece un număr acolo unde funcția primește un șir. Codul de ieșire al rulării este `1`.

## Rulează testele care se potrivesc cu un nume

`--filter` primește un tipar Lua. Luna rulează doar testele al căror nume complet se potrivește cu el. În tipar, escapează caracterele `-`, `.` și `(` cu `%`:

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Rulează fișiere în paralel și setează o limită de timp

`-j` setează câte fișiere rulează în același timp. `--timeout` setează numărul de secunde pe care le poate rula un fișier. Un fișier care rulează mai mult este oprit și eșuează:

```sh
luna test -j 4 --timeout 10
```

Fără aceste opțiuni, luna folosește setările `[test]` din `Luna.toml`. Valorile implicite sunt un fișier pe nucleu și 60 de secunde. Vezi [Luna.toml](../reference/toml.md).

## Compară o valoare cu un snapshot

[`test.snapshot`] compară o valoare cu textul salvat de o rulare anterioară. Prima rulare scrie snapshot-ul lângă fișierul de test, în `__snapshots__`. Când ieșirea se schimbă intenționat, rulează `luna test --update-snapshots` ca să scrii textul modificat:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Verifică exemplele din documentație

Exemplele din comentariile de documentare și din ghiduri rulează și ele ca teste. În ieșirea de mai sus, `src/greet.lua` rulează `doc: greet.hello (block 1)`. Vezi [Documentează codul](document.md).

## Ce poate merge greșit

Fiecare problemă are un cod. Rulează `luna --explain` cu codul ca să vezi textul complet.

| Cod | Înseamnă | Ce să faci |
|---|---|---|
| `E0801` | Un test a eșuat: o aserțiune nu a fost adevărată, sau testul a ridicat o eroare. | Citește valoarea așteptată și cea reală din mesaj. |
| `E0802` | Procesul unui fișier s-a terminat cu o eroare sau un semnal. | Rulează fișierul singur cu `luna test <file>` și citește eroarea. |
| `E0803` | Un fișier a depășit limita sa de timp. | Mărește `--timeout` sau fă testul lent mai rapid. |
| `E0804` | Un fișier s-a terminat înainte să raporteze rezultatele, de exemplu după `os.exit`. | Scoate apelul `os.exit` din test. |

Fără un fișier care se potrivește cu tiparul, `luna test` afișează `no tests found` și iese cu `0`. Vezi [Depanare](../help/troubleshooting.md).

## Vezi și

- [Măsoară codul](bench.md): benchmark-urile din fișierele `*_bench.lua`.
- [`@std.test`]: fiecare funcție a modulului de test.
