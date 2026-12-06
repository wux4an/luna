---
title: Configura un projecte
order: 70
---

# Configura un projecte

Un projecte guarda la seva configuració a `Luna.toml`, a l'arrel. Luna llegeix el fitxer per a cada ordre del projecte. Aquesta guia mostra com definir l'entrada, la sortida i els objectius, i on es descriuen la resta de configuracions.

## Defineix l'entrada i la sortida

`[build]` defineix el programa que usen `luna build` i `luna run`. `entry` és el script, i `output` és el directori dels binaris:

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

Amb aquest fitxer, `luna run` executa `src/app.lua`, i `luna build` escriu `out/greeter`. Els camins són relatius al projecte, i no poden sortir-ne.

## Compila per a diversos objectius

`targets` enumera els objectius per als quals `luna build` compila. Cada objectiu dona un binari, amb el nom del paquet, el sistema operatiu i la CPU:

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Executar `luna build` en aquest projecte escriu dos binaris a `dist`:

```text
☾ luna build  greeter 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built greeter 0.1.0 in 0.8 s
  dist/greeter-linux-amd64   266 KB
  dist/greeter-linux-arm64   270 KB
```

Els flags de `luna build` substitueixen aquesta configuració. Per exemple, `luna build -t linux/rv64` compila només per a un objectiu. Vegeu [Compila per a una altra CPU](cross.md).

## Tria l'optimització

`optimize` accepta `speed` (per defecte), `size` o `debug`:

```toml
[build]
optimize = "size"
```

Vegeu [Fes un binari més petit](size.md) per a l'efecte de cada valor.

## Defineix les proves

`[test]` defineix on busca `luna test` els fitxers, quant pot durar cada fitxer i quants s'executen alhora:

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

Vegeu [Organitza i filtra les proves](tests.md).

## Defineix el lint, el format i la documentació

`[lint]` defineix els nivells dels lints. `[fmt]` defineix l'estil de `luna fmt`. `[doc]` defineix el lloc que compila `luna doc`. Cada un té la seva guia: [Configura el linter](lint.md), [Formata el codi](format.md) i [Documenta el codi](document.md).

## Comprova el fitxer

Luna rebutja un fitxer amb una clau desconeguda o un valor incorrecte abans que s'executi cap ordre. El missatge indica la clau i el seu codi. Per exemple, una clau mal escrita dona `E0602`. Vegeu [Resolució de problemes](../help/troubleshooting.md) i [Luna.toml](../reference/toml.md) per a cada taula i clau.

## Vegeu també

- [Luna.toml](../reference/toml.md): cada taula i clau, amb el seu tipus i el seu valor per defecte.
- [L'ordre luna](../reference/cli.md): els flags que substitueixen aquesta configuració.
