---
title: Documenta el codi
order: 60
---

# Documenta el codi

`luna doc` construeix un lloc de documentació a partir dels comentaris del teu codi Lua. Un comentari sobre una funció documenta aquella funció, i cada exemple d'un comentari s'executa com una prova. Aquesta guia mostra com escriure els comentaris, com revisar els exemples i com publicar el lloc.

## Escriu un comentari de documentació

Un comentari de documentació comença amb `---` i es posa just sobre la funció o la taula que descriu. La seva primera frase és el resum que apareix en les llistes. Les línies `---@param` i `---@return` indiquen els tipus dels valors. Un exemple és un bloc `lua` dins del comentari:

```lua no-run
local greet = {}

--- A greeting for `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

L'exemple del comentari és una prova. Mostra el valor que retorna la funció, i `luna test` el comprova.

## Llegeix un nom al terminal

Dona a `luna doc` un nom per imprimir-ne la documentació al terminal. Per a `greet.hello`, imprimeix la signatura de la funció, el seu resum, i els seus paràmetres i valors de retorn:

```sh
luna doc greet.hello
```

Un nom es busca en els mòduls del projecte, i després en `@std`. Els noms de `@std` s'escriuen amb el prefix, com en el codi: `luna doc @std.fs.read`. Un nom necessita un projecte, un `Luna.toml` al directori o més amunt. Fora d'un projecte, `luna doc greet.hello` s'atura de seguida amb l'error `E0715`. Els noms de `@std` funcionen a qualsevol lloc.

## Documenta fitxers

Dona a `luna doc` el camí d'un o més fitxers Lua per documentar aquests fitxers, en un projecte o no:

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

El terminal mostra cada mòdul dels fitxers amb cada element complet. Un argument és un fitxer quan és un fitxer que existeix, o quan acaba en `.lua`. Un fitxer `.lua` que no existeix és l'error `E0716`. Els fitxers i un nom junts són l'error `E0717`.

Les altres opcions també funcionen amb els fitxers. `-o dir` i `--serve` fan un lloc només amb aquests fitxers. `--check` executa els seus exemples i comprova la documentació. `--coverage` i `--format` només usen aquests fitxers.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Llegeix la documentació de luna i de @std

`luna doc @std` enumera els mòduls de la biblioteca estàndard al terminal, cadascun amb el seu resum, i `luna doc @std.fs.read` mostra un sol nom. Tots dos funcionen a qualsevol lloc. `@std` mai no escriu un lloc: `-o` i `--serve` amb ell s'aturen amb l'error `E0718`. `--format md|json`, `--check` i `--coverage` funcionen amb `@std`; `--format` escriu a la sortida estàndard.

Per llegir tota la documentació de luna, les seves guies i la referència de `@std`, com un lloc, executa:

```sh
luna --tour
```

Serveix el lloc que la compilació de luna ha instal·lat al costat del binari, a `localhost`, des del port 4242 (o el següent lliure), fins que premis Ctrl-C.

El lloc d'un projecte enllaça els noms de `@std` només quan `[doc] std_url` indica on és la seva referència; sense això, són codi normal.

## Revisa els exemples

`luna doc --check` executa els exemples de la documentació, igual que ho fa `luna test`. No escriu res. Un exemple que falla és un error, amb el codi `L8002`:

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Troba els noms sense documentació

`luna doc --coverage` mostra la proporció de cada mòdul que té documentació i exemples:

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

Els lints de `doc` també revisen els comentaris. Per exemple, `broken-doc-link` informa d'un enllaç a un nom que no existeix. Vegeu [Codis d'error i de lint](../reference/codes.md).

## Construeix el lloc

Executa `luna doc` sense un nom. Escriu el lloc a `dist/doc`, que és el `output` de `[doc]`:

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Obre `dist/doc/index.html` en un navegador. El lloc és una carpeta de fitxers estàtics. Copia la carpeta a qualsevol servidor web per publicar-la.

Per veure els canvis mentre edites, executa `luna doc --serve`. Serveix el lloc a `localhost`, el reconstrueix a cada canvi i recarrega el navegador.

## Afegeix guies

Cada fitxer Markdown de `docs` és una pàgina del lloc. Una guia comença amb un front matter que indica el seu títol i el seu lloc a la barra lateral:

```md
---
title: Your first project
order: 30
---
```

El directori `docs` és el valor per defecte. Defineix `guides` a `[doc]` per fer servir un altre directori. Per enllaçar un element del codi, posa'n el nom entre claudàtors i amb tipografia de codi, com a ``[`greet.hello`]``.

## Tradueix les guies

Escriu una traducció com un fitxer Markdown al costat de l'original. Afegeix l'idioma al nom, abans de `.md`: `docs/start/hello.md` en castellà és `docs/start/hello.es.md`, i la portada `docs/index.md` és `docs/index.es.md`. No cal configurar res.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

Els idiomes són els valors que accepta `language` a `[doc]`: `en`, `es`, `pt`, `fr`, `it`, `ro` i `ca`. Un nom com `v1.2.md` és una guia normal, perquè `2` no és un idioma.

`luna doc` construeix el lloc una vegada per cada idioma que troba. L'idioma de les guies (`language`, `en` per defecte) és a l'arrel del lloc. Cada altre idioma és en un directori propi: `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. En cada idioma:

- El text del lloc (Search, Parameters, Returns) és en aquell idioma.
- Una guia és la seva traducció quan n'hi ha una. Si no, és l'original, amb una nota que diu que encara no està traduïda.
- Les pàgines de mòduls i tipus són les mateixes. Els comentaris de documentació no es tradueixen.
- Cada guia té el títol i el `order` del seu propi front matter.
- Un enllaç a una altra guia, com `[next](next.md)`, va a la pàgina del mateix idioma.
- La cerca, l'índex i les còpies en Markdown són les d'aquell idioma.

Quan el lloc té més d'un idioma, la barra superior té un menú per canviar d'idioma. Cada entrada és un enllaç a la mateixa pàgina.

Una traducció és una guia, i el seu codi pot diferir del de l'original. `luna test` i `luna doc --check` executen els seus exemples com a proves pròpies, i revisen els seus blocs `no-run`.

Una traducció necessita el seu original. Si `docs/start/hello.md` no existeix, `docs/start/hello.es.md` és un error, `E0714`, que n'indica el fitxer. Una traducció a l'idioma de les guies també és un error.

## Defineix la configuració del lloc

La taula `[doc]` de `Luna.toml` defineix el títol, el logo, el color d'accent i els enllaços als fitxers de codi font. Vegeu [Luna.toml](../reference/toml.md).

## Canvia els colors

Defineix els colors del lloc a `[doc.theme]`, i els colors del seu tema fosc a `[doc.theme.dark]`. Cada nom és opcional:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Construeix el lloc de nou per veure'ls. Cada nom que accepta el tema és a [`[doc.theme]`](../reference/toml.md#doctheme).

## Què pot sortir malament

- Un exemple que falla atura `luna doc --check` amb el codi de sortida `1`. Llegeix el missatge: indica la línia del comentari.
- Una traducció sense el seu original atura `luna doc`, `luna doc --check` i `luna test` amb `E0714`. Escriu l'original, o canvia el nom del fitxer.
- Un nom privat, com `_helper` o un marcat amb `---@private`, queda fora del lloc. Fes servir `--private` per incloure'l.

## Vegeu també

- [Organitza i filtra les proves](tests.md): les proves que executa `luna test`, amb els exemples.
- [Configura un projecte](config.md): la configuració `[doc]` de `Luna.toml`.
