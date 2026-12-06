---
title: Vezi cum se îmbină modulele
order: 25
---

# Vezi cum se îmbină modulele

`luna graph` arată cum este făcut un program din module: ce modul depinde de care, ce vine din `@std` și din bibliotecile tale, unde sunt ciclurile și ce adaugă fiecare piesă unui binar. Citește aceleași `require` literale pe care `luna build` le găsește în bytecode, deci nu rulează niciodată programul tău.

## Citește arborele

Fără argumente, `luna graph` desenează intrarea proiectului și ce cere ea. Merge și un fișier: `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Fiecare modul atârnă sub primul modul care l-a cerut, în ordinea `require`-urilor. `↑` marchează un modul deja arătat mai sus, `↺` un require care închide un ciclu (ciclurile sunt listate la sfârșit, cu tot drumul) și `◆` un modul cu cod nativ. Modulele unei biblioteci arată pachetul între paranteze drepte. Adaugă `--std` ca să extinzi `@std`: modulele, părțile interne și nucleele native. `--depth 2` păstrează ce e cel mult la două `require`-uri de intrare, numărate pe drumul cel mai scurt (ce cere intrarea direct rămâne mereu la 1); un modul care a pierdut ce cere se termină cu `…`. Semnele estompate spun `generat` pentru un modul făcut de `build.lua` și `neobținut` pentru o dependență ai cărei fișiere nu sunt pe disc. Arborele încape în lățimea terminalului: un nume lung se taie cu `…`, iar un lanț adânc își pliază indentarea în `…(+N)`.

## Alege un format

`--format` alege cum se scrie graful:

| Format | Ce primești |
|---|---|
| `tree` | arborele de mai sus, implicit |
| `grouped` | modulele proiectului, apoi pachetele și `@std` în blocuri, cu cine le folosește |
| `dot` | DOT de Graphviz, pentru alte unelte |
| `json` | același graf cu `version`, `nodes`, `edges` (cu linia fiecărui `require`) și `cycles`, pentru programe și agenți |
| `svg` | o imagine desenată de luna, cu `--layout down\|right\|radial` și `--style box\|dot` |
| `treemap` | un SVG ale cărui dreptunghiuri sunt ce adaugă fiecare modul unui binar |

O imagine cere `-o fișier` sau un pipe: `luna graph --format svg -o modules.svg`. SVG-ul nu are scripturi, urmează tema deschisă și închisă, iar fiecare modul este un grup cu un titlu care arată numele, pachetul și calea când treci cu mouse-ul și, cu `--sizes`, mărimea și ce ar economisi eliminarea lui.

## Află cine folosește un modul

`--focus` păstrează de ce depinde un modul și ce îl folosește:

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## Vezi cât cântărește fiecare modul

`--sizes` adaugă două coloane: ce adaugă fiecare modul unui binar și ce ar economisi eliminarea lui, numărând doar ce nu mai cere altceva. Modulele Lua cântăresc bytecode-ul lor, iar modulele native din `@std` obiectul compilat pentru țintă. Alege-le cu `-t` și `-O` ca în `luna build`; au sens doar cu `--sizes` (sau `--format treemap`), iar fără el sunt o eroare de utilizare.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B       471 B
│   ├── util                                                                    220 B       220 B
│   └── @std.tablex                                                           27.5 KB     27.5 KB
└── @std.int64 ◆                                                              41.3 KB     41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Vezi pachetele

`luna graph --deps` arată pachetele din `Luna.lock`, fiecare cu versiunea fixată și modulele pe care le oferă, sub pachetele care îl cer. Un pachet deja arătat e marcat `↑`, unul care duce înapoi la un pachet de deasupra `↺`, iar unul pe care lock-ul nu îl are `(nu e în Luna.lock)`. Un proiect care declară `[dependencies]` dar nu are `Luna.lock` primește o eroare care trimite la `luna tidy`.

## Ce merită știut

- `luna graph` nu descarcă niciodată nimic. Citește `Luna.lock` și ce e în `.luna/deps`: o dependență ai cărei fișiere lipsesc e un nod marcat `neobținut` (`luna tidy` le descarcă). Nu scrie nimic în `.luna/`; rulează doar `build.lua` al proiectului, ca `luna build`.
- Fiecare `require` literal e o muchie, chiar și cel dintr-o funcție, deci un `require` leneș (cel care evită un ciclu la încărcare, ca cel dintre `@std.tty` și `@std.color`) apare ca ciclu.
- Un modul care nu se găsește sau un fișier care nu compilează oprește graful cu eroarea pe care ar da-o `luna build`.
- `-o` nu suprascrie niciodată un modul al programului.

## În site-ul de documentație

`luna doc` adaugă o pagină „Graful modulelor” în site-ul unui proiect cu intrare: SVG-ul și arborele ca text, fiecare nume legat de pagina modulului său.
