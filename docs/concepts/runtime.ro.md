---
title: Rulare și construire
order: 20
---

# Rulare și construire

`luna run` și un binar făcut cu `luna build` rulează programul tău pe același runtime Lua 5.1. Runtime-ul este un singur fișier C, `src/runtime/runtime.c`, pe care îl folosesc ambele căi. Acesta completează `arg`, afișează un traceback când programul eșuează și setează codul de ieșire, ca programul standard `lua`. Pentru că ambele căi îl folosesc, un program se comportă la fel în fiecare caz.

Ce diferă este de unde vin modulele și cum arată erorile.

- **`luna run`** găsește modulele pe disc, în directorul scriptului și în directorul lui `lib/`. Afișează și codurile de eroare ale lunii și linia sursă, după cum arată [Primul tău program](../start/hello.md).
- **Un binar** are modulele în interior. Nu citește niciodată un modul de pe disc. Afișează mesajul Lua și traceback-ul, fără cadrul de cod al lunii. Un program care eșuează în ambele moduri arată astfel:

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## Ce face luna build

`luna build` face binarul în acești pași:

1. Compilează scriptul în bytecode Lua, în interiorul lunii.
2. Găsește apelurile `require` în bytecode, nu în text. Un comentariu sau un șir nu pot adăuga un modul. Urmărește fiecare modul în același fel, deci fiecare modul de care are nevoie programul intră în binar.
3. Compilează mașina virtuală Lua și runtime-ul pentru țintă, o singură dată. Rezultatul îl păstrează într-un cache. Cache-ul este `LUNA_CACHE_DIR`, sau `$XDG_CACHE_HOME/luna`, sau `~/.cache/luna`.
4. Scrie un fișier C care conține bytecode-ul și o tabelă de module. Fișierul C nu are cod propriu.
5. Leagă runtime-ul din cache, fișierul C și modulele native `@std` pe care le folosește programul.

Binarul pornește fără să parseze sursa. Bytecode-ul lui este gata de rulare.

## De ce binarul este mic

Un binar conține mașina virtuală, runtime-ul, bytecode-ul și doar modulele `@std` pe care le cere programul. Biblioteca C este legată static, deci binarul nu are nevoie de un interpretor sau de o bibliotecă partajată. Același proiect dă aceste dimensiuni:

| Mod | Dimensiune în octeți | Folosește-l când |
|---|---|---|
| `-O speed` (implicit) | 272,152 | vrei cel mai rapid cod |
| `-O size` | 235,192 | trimiți printr-o conexiune lentă |
| `-O debug` | 1,174,992 | depanezi chiar binarul |

Dimensiunile vin de la un proiect cu un `print` și un modul. Un program care folosește mai multe module `@std` este mai mare. Raportul de construire listează modulele incluse.

## Compromisul

Luna ar putea copia sursa în binar și să o parseze la pornire, cum fac multe unelte. În schimb o compilează, deci pornirea face mai puțină muncă, iar binarul nu depinde niciodată de existența unui fișier sursă. Costul este că pentru construire ai nevoie de luna. Binarul singur este suficient pentru a rula programul.

Vezi și: [Proiecte și rădăcini](roots.md) pentru modul în care sunt găsite modulele și [Ținte](targets.md) pentru platforme.
