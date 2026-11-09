---
title: Codis d'error
order: 50
---

# Codis d'error

Cada missatge que imprimeix luna té un codi, com `E0201`. El codi indica el tipus de problema, i es manté igual d'una versió a una altra. Busca un codi amb `luna --explain`. Imprimeix què significa el codi, un exemple i la solució:

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

El codi també té un nom, `call-nil` en aquest cas. `luna --explain` accepta el codi o el nom.

## Tres tipus de codi

- **E** és un error. Luna s'atura, i el programa no s'executa o no acaba. `E0102` és un error de sintaxi. `E0204` és una crida a un camp que conté `nil`.
- **W** és un avís que luna dona per si mateix, per exemple sobre els lints d'un programa en el moment de compilar. `W0401` n'és un.
- **L** és un lint. Els lints venen de `luna lint`, que revisa el teu codi abans d'executar-lo. Cada lint pertany a un grup, i el grup fixa el nivell per defecte.

Els codis E s'agrupen per part de luna. `E00` cobreix fitxers i processos. `E01` cobreix la sintaxi de Lua. `E02` cobreix els errors d'execució. `E03` cobreix els mòduls, `E04` `luna build`, `E05` `@std.embed`, `E06` els projectes, `E07` la línia d'ordres, `E08` `luna test` i `E09` `luna fmt`.

## Grups i nivells de lint

Els grups de lint són els de Clippy, i cadascun té un nivell per defecte:

| Grup | Nivell per defecte | Què troba |
|---|---|---|
| `correctness` | deny | Codi incorrecte. Falla en executar-se, o no fa el que diu. |
| `suspicious` | warn | Codi que probablement és incorrecte. |
| `style` | warn | Codi que funciona però es llegeix malament. |
| `complexity` | warn | Codi més complicat del que cal. |
| `perf` | warn | Codi que fa més feina de la necessària. |
| `pedantic` | allow | Regles estrictes que estan desactivades per defecte. |
| `annotations` | warn | Anotacions de LuaLS incorrectes o que falten. |
| `doc` | warn | Problemes de documentació, com un enllaç a un nom que no existeix. |

Un nivell és un de `allow`, `warn` o `deny`. `deny` fa que el lint sigui un error. Canvia un nivell a `[lint.levels]` de `Luna.toml`, o a la línia d'ordres amb `-A` (allow), `-W` (warn) i `-D` (deny). L'ordre `luna lint -D warnings` converteix cada avís en un error, cosa que va bé per a una tasca d'integració contínua.

## Els errors aturen una compilació

`luna build` rebutja un programa que té un lint de nivell error. Diu quin lint i quin codi és, i no compila res:

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

L'opció `--no-lint` compila igualment el programa. Usa-la només quan sàpigues que el lint no s'aplica.

## Per què codis

Un missatge amb codi es pot buscar, enllaçar des de la documentació i mantenir estable. El text d'un codi pot millorar en una versió posterior, però el seu significat no canvia. Per llistar cada codi i cada lint, llegeix la [referència de codis](../reference/codes.md). Per llistar els lints i els seus nivells, executa `luna lint --list`.

Vegeu també: [El teu primer programa](../start/hello.md), on llegeixes un error i l'expliques.
