---
title: Compila per un'altra CPU
order: 80
---

# Compila per un'altra CPU

`luna build` compila un binario per la macchina su cui gira, a meno che tu non chieda un altro target. Passa `-t` con il target per compilare per una CPU diversa. Questa guida compila un programma per Linux Arm a 64 bit su una macchina x86, e ne controlla il risultato.

## Compila per un altro target

Dai a `-t` il target, e a `-o` il nome del binario:

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

I target sono `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` e `macos/amd64`. Ognuno ha anche una forma breve, come `arm64` o `rv64`. Vedi [Target e modalità di ottimizzazione](../reference/targets.md) per ogni forma di scrittura.

## Controlla la CPU del binario

`luna readelf` mostra l'intestazione di un file ELF, il formato dei binari Linux. La sua riga `Machine` indica la CPU:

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

La riga `Machine` dice `AArch64`, il nome dell'Arm a 64 bit. Esegui il binario su una macchina Linux Arm a 64 bit. Su una macchina x86, anche `qemu-aarch64` esegue il binario.

## Compila per più target

Più flag `-t` compilano più binari. Senza `-o`, ogni binario prende il nome del programma, del sistema operativo e della CPU. In un progetto, i binari vanno nella directory `output` di `[build]`. Vedi [Configura un progetto](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## Cosa può andare storto

- `error[E0403]` significa che il target non è ancora supportato. WebAssembly, FreeBSD e le CPU a 32 bit non sono ancora compilati. Vedi [Risoluzione dei problemi](../help/troubleshooting.md).
- `error[E0408]` significa che `-o` è stato dato con più target. Rimuovi `-o`, oppure compila ogni target da solo.

## Vedi anche

- [Compila C con luna cc](native.md): il compilatore C compila per gli stessi target.
- [Rendi un binario più piccolo](size.md): le modalità di ottimizzazione.
