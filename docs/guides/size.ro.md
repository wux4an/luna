---
title: Fă un binar mai mic
order: 90
---

# Fă un binar mai mic

Un binar conține runtime-ul Lua, modulele pe care le încarcă programul și modulele din `@std` pe care le cere. Acest ghid arată cum faci binarul mai mic și ce îl face mai mare.

## Optimizează pentru dimensiune

Dă `-O size` lui `luna build`. Optimizează codul C pentru dimensiune și scoate codul pe care binarul nu îl folosește:

```sh
luna build app.lua -O size
```

Implicitul, `-O speed`, face un binar care rulează mai repede și este puțin mai mare. `-O debug` păstrează totul și este cel mai mare. Vezi [Ținte și moduri de optimizare](../reference/targets.md).

## Compară dimensiunile

Aceste dimensiuni vin de la această versiune a lui luna, compilată pentru `linux/amd64`. Un program care afișează o linie și programe care cer un modul din `@std`:

| Program | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271,672 bytes | 234,712 bytes |
| cere `@std.json` | 308,312 bytes | 266,296 bytes |
| cere `@std.markdown` | 783,672 bytes | 694,808 bytes |
| cere `@std.regex` | 973,240 bytes | 796,856 bytes |

Dimensiunile se schimbă între versiunile lui luna. Măsoară propriul program cu `ls -l` după fiecare compilare.

## Cere doar ce folosești

Luna leagă un modul din bibliotecă standard doar când programul îl cere printr-un nume literal, cum ar fi `require("@std.regex")`. Un modul pe care programul nu îl cere niciodată nu adaugă nimic la binar. Un modul cu o bibliotecă mare, cum ar fi [`@std.regex`] sau [`@std.markdown`], adaugă cel mai mult. Dacă ai nevoie doar de o funcție, ia în considerare un modul cu mai puțin cod.

## Scoate informațiile de depanare

`-O speed` și `-O size` înlătură simbolurile și funcțiile nefolosite. Numerele de linie ale codului Lua rămân, deci un traceback tot numește liniile. Folosește `-O debug` doar când ai nevoie de informațiile de depanare ale codului C.

## Ce poate merge greșit

- `-O size` face un binar care nu este mai rapid. Folosește `-O speed` când programul face multă muncă și măsoară ambele variante.
- Un modul pe care programul îl cere printr-o variabilă nu este găsit de `luna build`, deci nu este legat. Folosește un nume literal în `require`.

## Vezi și

- [Ținte și moduri de optimizare](../reference/targets.md): ce schimbă fiecare mod.
- [Livrează fișiere în interiorul binarului](embed.md): fișierele care intră în binar.
