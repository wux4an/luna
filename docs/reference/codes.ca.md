---
title: Codis d'error i de lint
order: 50
---

# Codis d'error i de lint

Cada missatge que imprimeix luna té un codi, com `E0299` o `L1002`. Un codi conserva el seu significat per sempre. Un nom, com `unchecked-result`, designa la mateixa cosa, i luna l'accepta on accepta un codi.

## Els tres tipus

| Prefix | Tipus | Significat |
|---|---|---|
| `E` | Error | Luna s'atura. |
| `W` | Avís | Luna l'informa i continua. |
| `L` | Lint | El troba el linter de `luna lint`. El seu nivell diu si és un error, un avís o si és silenciós. |

El número té quatre dígits. El primer dígit agrupa els codis d'una àrea. Per exemple, `E0201` a `E0299` són els errors d'un programa en execució, i `L1000` a `L1054` són els lints del grup de correcció.

## Nivells de lint

Un lint té un de tres nivells: `allow` (silenciós), `warn` (un avís) o `deny` (un error, que fa que `luna lint` acabi amb `1`). Cada grup té un nivell per defecte:

| Grup | Nivell per defecte | Què troba |
|---|---|---|
| `correctness` | `deny` | Codi que falla o es comporta malament en temps d'execució. |
| `suspicious` | `warn` | Codi que probablement és incorrecte. |
| `style` | `warn` | Codi que funciona però es llegeix malament. |
| `complexity` | `warn` | Codi que es pot simplificar. |
| `perf` | `warn` | Codi lent sense motiu. |
| `pedantic` | `allow` | Comprovacions estrictes que la majoria del codi no necessita. |
| `annotations` | `warn` | Errors en les anotacions `---@`. |
| `doc` | `warn` | Problemes en els comentaris de documentació i en les guies. |

Canvieu un nivell a la taula [`[lint.levels]`](toml.md), o amb `-A`, `-W` i `-D` a la línia de comandes. Vegeu [Configurar el linter](../guides/lint.md).

## Busqueu un codi

Executeu `luna --explain` amb un codi o un nom. Imprimeix què significa el codi, un exemple i la solució:

```sh
luna --explain E0299
```

```text
E0299 error-raised: an error the program raised itself (`error(...)`)

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.
...

```

L'explicació d'un lint funciona igual, amb el seu nom:

```sh
luna --explain unchecked-result
```

```text
L2050 unchecked-result: the `nil, message, code` of an @std function is dropped

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.
...
```

Per llistar cada lint amb el seu grup i el seu nivell per defecte, executeu `luna lint --list`. La llista completa de codis, amb un exemple i una solució per a cadascun, és a `internals/errors.md` del repositori.

## Vegeu també

- [Resolució de problemes](../help/troubleshooting.md): els missatges que és més probable que veieu, i què fer amb cadascun.
- [La comanda luna](cli.md): les opcions de `luna lint` i de `luna --explain`.
