---
title: Veure com encaixen els mòduls
order: 25
---

# Veure com encaixen els mòduls

`luna graph` mostra com es compon un programa de mòduls: quin mòdul depèn de quin, què ve de `@std` i de les teves llibreries, on són els cicles i què aporta cada peça a un binari. Llegeix els mateixos `require` literals que `luna build` troba al bytecode, així que mai no executa el teu programa.

## Llegir l'arbre

Sense arguments, `luna graph` dibuixa l'entrada del projecte i el que requereix. Un fitxer també serveix: `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Cada mòdul penja del primer mòdul que el va requerir, en l'ordre dels `require`. `↑` marca un mòdul que ja es mostra a dalt, `↺` un require que tanca un cicle (els cicles es llisten amb el camí complet al final) i `◆` un mòdul amb codi natiu. Els mòduls d'una llibreria mostren el paquet entre claudàtors. Afegeix `--std` per expandir `@std`: els seus mòduls, parts internes i nuclis natius. `--depth 2` conserva el que és com a màxim a dos `require` de l'entrada, comptats pel camí més curt (el que l'entrada requereix directament sempre queda a 1); un mòdul que ha perdut el que requereix acaba en `…`. Les marques atenuades diuen `generat` per a un mòdul que ha fet `build.lua` i `no baixat` per a una dependència els fitxers de la qual no són al disc. L'arbre cap a l'amplada del terminal: un nom llarg es talla amb `…` i una cadena profunda plega la sagnia en `…(+N)`.

## Triar un format

`--format` tria com s'escriu el graf:

| Format | Què obtens |
|---|---|
| `tree` | l'arbre de dalt, el predeterminat |
| `grouped` | els mòduls del projecte, després els paquets i `@std` en blocs, amb qui els usa |
| `dot` | DOT de Graphviz, per a altres eines |
| `json` | el mateix graf amb `version`, `nodes`, `edges` (amb la línia de cada `require`) i `cycles`, per a programes i agents |
| `svg` | una imatge que dibuixa luna, amb `--layout down\|right\|radial` i `--style box\|dot` |
| `treemap` | un SVG els rectangles del qual són el que cada mòdul afegeix a un binari |

Una imatge necessita `-o fitxer` o una canonada: `luna graph --format svg -o modules.svg`. L'SVG no té scripts, segueix el tema clar i fosc, i cada mòdul és un grup amb un títol que mostra el nom, el paquet i el camí en passar-hi el ratolí i, amb `--sizes`, la mida i el que estalviaria treure'l.

## Trobar qui usa un mòdul

`--focus` conserva d'allò que depèn un mòdul i el que l'usa:

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## Veure quant pesa cada mòdul

`--sizes` afegeix dues columnes: el que cada mòdul afegeix a un binari i el que estalviaria treure'l, comptant només el que res més requereix. Els mòduls Lua pesen el seu bytecode i els mòduls natius de `@std` el seu objecte compilat per al destí. Tria'ls amb `-t` i `-O` com a `luna build`; només tenen sentit amb `--sizes` (o `--format treemap`) i sense són un error d'ús.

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

## Veure els paquets

`luna graph --deps` mostra els paquets de `Luna.lock`, cadascun amb la versió fixada i els mòduls que proveeix, sota els paquets que el requereixen. Un paquet ja mostrat es marca `↑`, un que torna a un paquet de dalt `↺` i un que el lock no té `(no és a Luna.lock)`. Un projecte que declara `[dependencies]` però no té `Luna.lock` rep un error que apunta a `luna tidy`.

## Què convé saber

- `luna graph` no baixa mai res. Llegeix `Luna.lock` i el que hi ha a `.luna/deps`: una dependència els fitxers de la qual no hi són és un node marcat `no baixat` (`luna tidy` els baixa). No escriu res a `.luna/`; només executa el `build.lua` del projecte, com `luna build`.
- Cada `require` literal és una aresta, també el que és dins d'una funció, així que un `require` mandrós (el que evita un cicle en carregar, com el de `@std.tty` i `@std.color`) apareix com a cicle.
- Un mòdul que no es troba, o un fitxer que no compila, atura el graf amb l'error que donaria `luna build`.
- `-o` mai no sobreescriu un mòdul del programa.

## Al lloc de documentació

`luna doc` afegeix una pàgina «Graf de mòduls» al lloc d'un projecte amb entrada: l'SVG i l'arbre com a text, cada nom enllaçat a la pàgina del seu mòdul.
