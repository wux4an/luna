---
title: Coduri de eroare
order: 50
---

# Coduri de eroare

Fiecare mesaj pe care îl afișează luna are un cod, de exemplu `E0201`. Codul spune ce fel de problemă este și rămâne același de la o versiune la alta. Caută un cod cu `luna --explain`. Comanda afișează ce înseamnă codul, un exemplu și remedierea:

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

Codul are și un nume, aici `call-nil`. `luna --explain` acceptă fie codul, fie numele.

## Trei tipuri de coduri

- **E** este o eroare. Luna se oprește, iar programul nu rulează sau nu se termină. `E0102` este o eroare de sintaxă. `E0204` este un apel al unui câmp care conține `nil`.
- **W** este un avertisment pe care luna îl dă singură, de exemplu despre lint-urile unui program la construire. `W0401` este unul dintre ele.
- **L** este un lint. Lint-urile vin de la `luna lint`, care verifică codul înainte de rulare. Fiecare lint aparține unui grup, iar grupul stabilește nivelul implicit.

Codurile E sunt grupate după partea din luna la care se referă. `E00` acoperă fișierele și procesele. `E01` acoperă sintaxa Lua. `E02` acoperă erorile la rulare. `E03` acoperă modulele, `E04` `luna build`, `E05` `@std.embed`, `E06` proiectele, `E07` linia de comandă, `E08` `luna test` și `E09` `luna fmt`.

## Grupuri de lint-uri și niveluri

Grupurile de lint-uri sunt cele din Clippy, iar fiecare are un nivel implicit:

| Grup | Nivel implicit | Ce găsește |
|---|---|---|
| `correctness` | deny | Cod greșit. Eșuează la rulare sau nu face ce spune. |
| `suspicious` | warn | Cod care probabil este greșit. |
| `style` | warn | Cod care funcționează, dar se citește greu. |
| `complexity` | warn | Cod mai complicat decât trebuie. |
| `perf` | warn | Cod care face mai multă muncă decât trebuie. |
| `pedantic` | allow | Reguli stricte, dezactivate implicit. |
| `annotations` | warn | Adnotări LuaLS greșite sau lipsă. |
| `doc` | warn | Probleme de documentație, de exemplu un link către un nume care nu există. |

Un nivel este `allow`, `warn` sau `deny`. `deny` face din lint o eroare. Schimbă un nivel în `[lint.levels]` din `Luna.toml` sau din linia de comandă cu `-A` (allow), `-W` (warn) și `-D` (deny). Comanda `luna lint -D warnings` transformă fiecare avertisment într-o eroare, ceea ce este potrivit pentru un job de integrare continuă.

## Erorile opresc o construire

`luna build` refuză un program care are un lint de nivel eroare. Numește lint-ul și codul și nu construiește nimic:

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Steagul `--no-lint` construiește totuși programul. Folosește-l doar când știi că lint-ul nu se aplică.

## De ce coduri

Un mesaj cu cod poate fi căutat, poate fi legat din documentație și rămâne stabil. Textul unui cod poate fi îmbunătățit într-o versiune ulterioară, dar sensul lui nu se schimbă. Pentru a enumera fiecare cod și lint, citește [referința codurilor](../reference/codes.md). Pentru a enumera lint-urile și nivelurile lor, rulează `luna lint --list`.

Vezi și: [Primul tău program](../start/hello.md), unde citești o eroare și o explici.
