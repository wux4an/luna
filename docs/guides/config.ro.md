---
title: Configurează un proiect
order: 70
---

# Configurează un proiect

Un proiect își păstrează setările în `Luna.toml`, în rădăcina sa. Luna citește fișierul pentru fiecare comandă din proiect. Acest ghid arată cum setezi intrarea, ieșirea și țintele, și unde sunt descrise celelalte setări.

## Setează intrarea și ieșirea

`[build]` setează programul pe care îl folosesc `luna build` și `luna run`. `entry` este scriptul, iar `output` este directorul binarelor:

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

Cu acest fișier, `luna run` rulează `src/app.lua`, iar `luna build` scrie `out/greeter`. Căile sunt relative la proiect și nu pot ieși din el.

## Compilează pentru mai multe ținte

`targets` listează țintele pentru care compilează `luna build`. Fiecare țintă dă un binar, numit după pachet, sistemul de operare și procesor:

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Rularea `luna build` în acest proiect scrie două binare în `dist`:

```text
☾ luna build  greeter 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built greeter 0.1.0 in 0.8 s
  dist/greeter-linux-amd64   266 KB
  dist/greeter-linux-arm64   270 KB
```

Opțiunile lui `luna build` înlocuiesc aceste setări. De exemplu, `luna build -t linux/rv64` compilează doar pentru o țintă. Vezi [Compilează pentru alt procesor](cross.md).

## Alege optimizarea

`optimize` acceptă `speed` (implicit), `size` sau `debug`:

```toml
[build]
optimize = "size"
```

Vezi [Fă un binar mai mic](size.md) pentru efectul fiecărei valori.

## Setează testele

`[test]` setează unde caută `luna test` fișierele, cât poate rula fiecare fișier și câte rulează în același timp:

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

Vezi [Organizează și filtrează testele](tests.md).

## Setează lint-ul, formatarea și documentația

`[lint]` setează nivelurile lint-urilor. `[fmt]` setează stilul lui `luna fmt`. `[doc]` setează site-ul pe care îl generează `luna doc`. Fiecare are propriul ghid: [Configurează linter-ul](lint.md), [Formatează codul](format.md) și [Documentează codul](document.md).

## Verifică fișierul

Luna respinge un fișier cu o cheie necunoscută sau cu o valoare greșită înainte ca vreo comandă să ruleze. Mesajul numește cheia și codul ei. De exemplu, o cheie scrisă greșit dă `E0602`. Vezi [Rezolvarea problemelor](../help/troubleshooting.md) și [Luna.toml](../reference/toml.md) pentru fiecare tabel și cheie.

## Vezi și

- [Luna.toml](../reference/toml.md): fiecare tabel și cheie, cu tipul și valoarea implicită.
- [Comanda luna](../reference/cli.md): opțiunile care înlocuiesc aceste setări.
