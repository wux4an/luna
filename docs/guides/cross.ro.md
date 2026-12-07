---
title: Compilează pentru alt procesor
order: 80
---

# Compilează pentru alt procesor

`luna build` compilează un binar pentru mașina pe care rulează, dacă nu ceri altă țintă. Dă `-t` cu ținta ca să compilezi pentru un alt procesor. Acest ghid compilează un program pentru Linux pe Arm de 64 de biți, de pe o mașină x86, și verifică rezultatul.

## Compilează pentru altă țintă

Dă `-t` cu ținta și `-o` cu numele binarului:

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

Țintele sunt `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` și `macos/amd64`. Fiecare are și o formă scurtă, cum ar fi `arm64` sau `rv64`. Vezi [Ținte și moduri de optimizare](../reference/targets.md) pentru fiecare scriere.

## Verifică procesorul binarului

`luna readelf` arată antetul unui fișier ELF, formatul binarelor Linux. Linia sa `Machine` numește procesorul:

```sh
luna readelf -h hello-arm64
```

```text
ELF Header:
  Magic:   7f 45 4c 46 02 01 01 00 00 00 00 00 00 00 00 00
  Class:                             ELF64
  Data:                              2's complement, little endian
  Version:                           1 (current)
  OS/ABI:                            UNIX - System V
  ABI Version:                       0
  Type:                              EXEC (Executable file)
  Machine:                           AArch64
  Version:                           0x1
  Entry point address:               0x21dcc0
  Start of program headers:          64 (bytes into file)
  Start of section headers:          275152 (bytes into file)
```

Linia `Machine` spune `AArch64`, numele Arm pe 64 de biți. Rulează binarul pe o mașină Linux Arm pe 64 de biți. Pe o mașină x86, `qemu-aarch64` rulează și el binarul.

## Compilează pentru mai multe ținte

Mai multe opțiuni `-t` compilează mai multe binare. Fără `-o`, fiecare binar primește numele programului, sistemului de operare și procesorului. Într-un proiect, binarele merg în directorul `output` din `[build]`. Vezi [Configurează un proiect](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## Ce poate merge prost

- `error[E0403]` înseamnă că ținta nu este încă suportată. WebAssembly, FreeBSD și procesoarele pe 32 de biți nu sunt încă compilate. Vezi [Rezolvarea problemelor](../help/troubleshooting.md).
- `error[E0408]` înseamnă că `-o` a fost dat cu mai multe ținte. Scoate `-o` sau compilează fiecare țintă separat.

## Vezi și

- [Compilează C cu luna cc](native.md): compilatorul C compilează pentru aceleași ținte.
- [Fă un binar mai mic](size.md): modurile de optimizare.
