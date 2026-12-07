---
title: Objectius i modes d'optimització
order: 40
---

# Objectius i modes d'optimització

Un objectiu és el sistema operatiu i la CPU on s'executa un binari. `luna build` compila per a la màquina local per defecte. L'opció `-t`, o `targets` a `[build]`, en demana d'altres. L'opció `-O` tria per a què s'optimitza el binari.

## Objectius admesos

Luna compila executables estàtics per a Linux amb la biblioteca C musl. Avui funcionen tres CPUs:

| Vosaltres escriviu | Triple | CPU |
|---|---|---|
| `linux/amd64`, `amd64`, `x86_64`, `x86_64-linux-musl` | `x86_64-unknown-linux-musl` | x86 de 64 bits |
| `linux/arm64`, `arm64`, `aarch64`, `aarch64-linux-musl` | `aarch64-unknown-linux-musl` | Arm de 64 bits |
| `linux/rv64`, `rv64`, `riscv64`, `riscv64-linux-musl` | `riscv64-unknown-linux-musl` | RISC-V de 64 bits |
| `windows/amd64`, `x86_64-windows-gnu` | `x86_64-unknown-windows-gnu` | Windows, x86 de 64 bits (mingw-w64, UCRT) |
| `macos/arm64`, `aarch64-macos` | `aarch64-apple-darwin` | macOS, Arm de 64 bits |
| `macos/amd64`, `x86_64-macos` | `x86_64-apple-darwin` | macOS, x86 de 64 bits |

Cada forma designa el mateix objectiu. La primera forma, `os/arch`, és la que cal usar. Un nom de CPU sol, com `arm64`, vol dir Linux. També s'accepten els triples `aarch64-linux-musl` i `x86_64-unknown-linux-musl`; qualsevol altre entorn que no sigui `musl` es rebutja.

Els programes de Windows i macOS es compilen des de Linux. Encara no tots els mòduls de `@std` hi funcionen: un programa que en requereix un que no funciona es rebutja amb `E0413`, i `internals/specs/release-pipeline.md` els llista. El binari de Windows és estàtic sobre la UCRT; el de macOS només és dinàmic sobre libSystem.

## Objectius que luna rebutja

Luna rebutja amb un codi d'error un objectiu que encara no compila. Els codis es descriuen a [Codis d'error i de lint](codes.md).

| Vosaltres escriviu | Resultat |
|---|---|
| `wasm`, `wasi`, `freebsd`, `windows/arm64` | `E0403`: el sistema operatiu encara no és compatible. |
| `linux/arm`, `linux/x86` | `E0403`: el format del bytecode de Lua és diferent del de la màquina (32 bits). |

Luna escriu bytecode de Lua 5.1, i la seva mida i el seu ordre de bytes han de coincidir amb els de l'objectiu. Els tres objectius de dalt comparteixen el format de 64 bits i little-endian de la màquina, així que el mateix bytecode s'executa en tots tres.

## Modes d'optimització

L'opció `-O`, o `optimize` a `[build]`, accepta un de tres valors. El valor per defecte és `speed`.

| Mode | Opcions del compilador de C | Binari |
|---|---|---|
| `speed` | `-O2`, `-ffunction-sections -fdata-sections` | El més ràpid. El codi no usat s'elimina i els símbols s'esborren. |
| `size` | `-Os`, `-ffunction-sections -fdata-sections` | El més petit. El codi no usat s'elimina i els símbols s'esborren. |
| `debug` | `-O0 -g` | Ho conserva tot, inclosa la informació de depuració. No s'elimina res. |

Cap mode elimina la informació de línies del codi Lua, així que un traceback encara mostra el fitxer i la línia.

## Mides d'un hola món

Mesurat amb aquesta versió de luna en `linux/amd64`, un programa que crida `print` ocupa uns 265 KiB amb `-O speed`, uns 230 KiB amb `-O size` i uns 1,1 MiB amb `-O debug`. Les mides canvien amb la versió de luna. Vegeu [Fer un binari més petit](../guides/size.md).

## Vegeu també

- [Compilar per a una altra CPU](../guides/cross.md): compilar per a `linux/arm64` des d'una altra màquina.
- [Luna.toml](toml.md): la taula `[build]`.
