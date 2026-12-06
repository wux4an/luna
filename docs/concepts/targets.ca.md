---
title: Objectius
order: 80
---

# Objectius

Un objectiu és el sistema operatiu i la CPU on s'executa un binari. El nomenes amb `-t`, en la forma `os/arch`: `linux/amd64`, `linux/arm64` o `linux/rv64`. Luna tradueix cada nom al triple que fa servir el seu compilador. `amd64` vol dir `x86_64`, `arm64` vol dir `aarch64` i `rv64` vol dir `riscv64`. Un nom sense el SO, com `-t arm64`, vol dir Linux.

| Objectiu | Triple | CPU |
|---|---|---|
| `linux/amd64` | `x86_64-linux-musl` | Intel i AMD de 64 bits |
| `linux/arm64` | `aarch64-linux-musl` | ARM de 64 bits |
| `linux/rv64` | `riscv64-linux-musl` | RISC-V de 64 bits |

Windows, macOS i WebAssembly estan previstos. Esmentar-ne un ara falla amb un error. Per a macOS, l'error és `E0403: macos/arm64: operating system not supported yet`.

## Binaris estàtics de Linux

Cada objectiu de Linux fa servir musl, una biblioteca de C petita, i cada binari és estàtic. Un binari porta la seva pròpia biblioteca de C, de manera que no necessita `libc.so` ni un carregador dinàmic a la màquina on s'executa. L'alternativa, enllaçar amb la biblioteca de C del sistema, només funciona en màquines amb una versió compatible. Luna va escollir binaris estàtics perquè un binari compilat una vegada s'executi en qualsevol màquina Linux de la seva CPU.

## Un bundle per objectiu

Un objectiu necessita el seu bundle: la biblioteca de C, les seves capçaleres i les biblioteques de runtime per a aquella CPU. El bundle de `x86_64` ve amb la compilació per defecte. Per als altres, compila el bundle una vegada. [Instal·la luna](../start/install.md) enumera les ordres.

Luna només accepta objectius de 64 bits en little-endian. El bytecode de Lua 5.1 depèn de la mida dels seus nombres i de l'ordre dels bytes, de manera que els tres objectius de Linux són els que coincideixen.

## Binaris reproduïbles

Luna dona els mateixos bytes per als mateixos fonts. Els noms de fitxer dins d'un binari són relatius a l'arrel del projecte, i no hi entra cap marca de temps ni cap camí de compilació. Compila una còpia d'un projecte en un altre directori, i compara els dos binaris:

```sh
cp -r hello ../hello-copy
(cd ../hello-copy && luna build)
cmp dist/hello ../hello-copy/dist/hello && echo "the same bytes"
```

```text
the same bytes
```

Els binaris reproduïbles et permeten comprovar el que distribueixes. Compila el projecte tu mateix, i compara els bytes amb el fitxer que has rebut.

## Diversos objectius a la vegada

Dona `-t` més d'una vegada per compilar per a diversos objectius en una sola ordre. Cada binari pren el seu nom de l'objectiu:

```sh
luna build -t linux/amd64 -t linux/arm64
```

```text
☾ luna build  hello 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built hello 0.1.0 in 0.7 s
  dist/hello-linux-amd64   266 KB
  dist/hello-linux-arm64   270 KB
```

Amb `-o`, només pots nomenar un objectiu, perquè un sol fitxer no pot contenir diversos programes. L'ordre aleshores s'atura amb un error. [El teu primer projecte](../start/project.md) compila un objectiu alhora.

## Les mides depenen de la CPU

El mateix projecte petit es compila a mides diferents per a cada objectiu. Mesurat aquí amb el mode per defecte `-O speed`, el projecte de [El teu primer projecte](../start/project.md) dona 266 KB per a `linux/amd64`, 270 KB per a `linux/arm64` i 221 KB per a `linux/rv64`. Els modes `-O` canvien la mida a cada objectiu, tal com mostra [Executar i compilar](runtime.md).

Vegeu també: [Instal·la luna](../start/install.md) per als bundles d'objectius, i la [referència d'objectius](../reference/targets.md) per a la taula de modes `-O`.
