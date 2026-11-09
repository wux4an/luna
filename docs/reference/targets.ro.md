---
title: Ținte și moduri de optimizare
order: 40
---

# Ținte și moduri de optimizare

O țintă este sistemul de operare și procesorul pe care rulează un binar. `luna build` construiește implicit pentru gazdă. Opțiunea `-t`, sau `targets` din `[build]`, cere altele. Opțiunea `-O` alege pentru ce este optimizat binarul.

## Ținte suportate

Luna construiește executabile statice pentru Linux, cu biblioteca C musl. Trei procesoare funcționează astăzi:

| Tu scrii | Triplet | Procesor |
|---|---|---|
| `linux/amd64`, `amd64`, `x86_64`, `x86_64-linux-musl` | `x86_64-unknown-linux-musl` | x86 pe 64 de biți |
| `linux/arm64`, `arm64`, `aarch64`, `aarch64-linux-musl` | `aarch64-unknown-linux-musl` | Arm pe 64 de biți |
| `linux/rv64`, `rv64`, `riscv64`, `riscv64-linux-musl` | `riscv64-unknown-linux-musl` | RISC-V pe 64 de biți |

Fiecare formă numește aceeași țintă. Prima formă, `os/arch`, este cea de folosit. Un nume simplu de procesor, de exemplu `arm64`, înseamnă Linux. Triplele `aarch64-linux-musl` și `x86_64-unknown-linux-musl` sunt și ele acceptate; orice alt mediu decât `musl` este refuzat.

## Ținte pe care luna le refuză

Luna refuză o țintă pe care nu o construiește încă, cu un cod de eroare. Codurile sunt descrise în [Coduri de eroare și lint](codes.md).

| Tu scrii | Rezultat |
|---|---|
| `windows/amd64`, `macos/arm64`, `wasm`, `wasi`, `freebsd` | `E0403`: sistemul de operare nu este încă suportat. |
| `linux/arm`, `linux/x86` | `E0403`: formatul de bytecode Lua diferă de cel al gazdei (32 de biți). |

Luna scrie bytecode Lua 5.1, iar dimensiunea și ordinea octeților lui trebuie să se potrivească cu ale țintei. Cele trei ținte de mai sus au același format al gazdei, 64 de biți little-endian, deci același bytecode rulează pe toate.

## Moduri de optimizare

Opțiunea `-O`, sau `optimize` din `[build]`, ia una din trei valori. Implicit este `speed`.

| Mod | Opțiuni ale compilatorului C | Binar |
|---|---|---|
| `speed` | `-O2`, `-ffunction-sections -fdata-sections` | Cel mai rapid. Codul nefolosit este eliminat, iar simbolurile sunt șterse. |
| `size` | `-Os`, `-ffunction-sections -fdata-sections` | Cel mai mic. Codul nefolosit este eliminat, iar simbolurile sunt șterse. |
| `debug` | `-O0 -g` | Păstrează totul, inclusiv informațiile de depanare. Nu se elimină nimic. |

Niciun mod nu elimină informația de linie a codului Lua, deci un traceback arată în continuare fișierul și linia.

## Dimensiuni ale unui hello world

Măsurat cu această versiune de luna pe `linux/amd64`, un program care apelează `print` are aproximativ 265 KiB cu `-O speed`, aproximativ 230 KiB cu `-O size` și aproximativ 1.1 MiB cu `-O debug`. Dimensiunile se schimbă odată cu versiunea lui luna. Vezi [Fă un binar mai mic](../guides/size.md).

## Vezi și

- [Construiește pentru un alt procesor](../guides/cross.md): construirea pentru `linux/arm64` pe altă mașină.
- [Luna.toml](toml.md): tabelul `[build]`.
