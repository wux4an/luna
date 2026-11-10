---
title: Un recorregut per Lua
order: 20
---

# Un recorregut per Lua

Aquest recorregut ensenya tot el llenguatge Lua 5.1 que executa luna. És per a lectors que coneixen un altre llenguatge de programació i no han usat Lua abans. Al final podràs llegir i escriure qualsevol programa en Lua 5.1, i sabràs com es comporta cada característica.

Cada pàgina té exemples breus amb els resultats mostrats. Executa'ls, canvia'ls i mira què passa. Cada pàgina es llegeix sola, així que pots llegir-les en qualsevol ordre, però l'ordre següent va des de les bases.

Luna executa Lua 5.1. Les versions posteriors de Lua afegeixen funcions que Lua 5.1 no té, així que el codi escrit per a elles pot no executar-se aquí. La pàgina [Trampes de Lua 5.1](gotchas.md) enumera les diferències que més sorprenen la gent.

Per executar un exemple, desa'l en un fitxer i passa el fitxer a `luna run`:

```sh
luna run example.lua
```

Les pàgines segueixen aquest ordre:

1. [Valors i tipus](values.md)
2. [Variables, àmbit i operadors](variables.md)
3. [Taules](tables.md)
4. [Funcions i clausures](functions.md)
5. [Flux de control i bucles](control.md)
6. [Cadenes i patrons](strings.md)
7. [Errors](errors.md)
8. [Mòduls i require](modules.md)
9. [Metataules i objectes](objects.md)
10. [Corrutines](coroutines.md)
11. [Trampes de Lua 5.1](gotchas.md)

L'ordre `luna --tour` serveix la documentació de luna, incloent-hi aquest recorregut, al teu ordinador.

Següent: [Valors i tipus](values.md).
