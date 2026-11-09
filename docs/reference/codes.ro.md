---
title: Coduri de eroare și lint
order: 50
---

# Coduri de eroare și lint

Fiecare mesaj pe care îl afișează luna are un cod, de exemplu `E0299` sau `L1002`. Un cod își păstrează sensul pentru totdeauna. Un nume, de exemplu `unchecked-result`, înseamnă același lucru, iar luna îl acceptă oriunde acceptă un cod.

## Cele trei tipuri

| Prefix | Tip | Înseamnă |
|---|---|---|
| `E` | Eroare | Luna se oprește. |
| `W` | Avertisment | Luna îl raportează și merge mai departe. |
| `L` | Lint | Găsit de linterul lui `luna lint`. Nivelul lui spune dacă e eroare, avertisment sau tăcere. |

Numărul are patru cifre. Prima cifră grupează codurile unei zone. De exemplu, `E0201` până la `E0299` sunt erorile unui program care rulează, iar `L1000` până la `L1054` sunt lint-urile grupului de corectitudine.

## Nivelurile lint-urilor

Un lint are unul din trei niveluri: `allow` (tăcut), `warn` (avertisment) sau `deny` (eroare, care face ca `luna lint` să iasă cu `1`). Fiecare grup are un nivel implicit:

| Grup | Nivel implicit | Ce găsește |
|---|---|---|
| `correctness` | `deny` | Cod care eșuează sau se comportă greșit la rulare. |
| `suspicious` | `warn` | Cod care probabil e greșit. |
| `style` | `warn` | Cod care funcționează, dar se citește prost. |
| `complexity` | `warn` | Cod care poate fi mai simplu. |
| `perf` | `warn` | Cod care e lent fără motiv. |
| `pedantic` | `allow` | Verificări stricte pe care cele mai multe coduri nu le cer. |
| `annotations` | `warn` | Greșeli în adnotările `---@`. |
| `doc` | `warn` | Probleme în comentariile de documentație și în ghiduri. |

Schimbă un nivel în tabelul [`[lint.levels]`](toml.md), sau cu `-A`, `-W` și `-D` în linia de comandă. Vezi [Configurează linterul](../guides/lint.md).

## Caută un cod

Rulează `luna --explain` cu un cod sau un nume. Afișează ce înseamnă codul, un exemplu și corectura:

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

Explicația unui lint funcționează la fel. Cu numele lui:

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

Ca să listezi fiecare lint cu grupul și nivelul lui implicit, rulează `luna lint --list`. Lista completă a codurilor, cu un exemplu și o corectură pentru fiecare, este în `internals/errors.md` din depozit.

## Vezi și

- [Depanare](../help/troubleshooting.md): mesajele pe care e cel mai probabil să le vezi și ce să faci cu ele.
- [Comanda luna](cli.md): opțiunile lui `luna lint` și ale lui `luna --explain`.
