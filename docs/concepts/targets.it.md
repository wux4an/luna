---
title: Target
order: 80
---

# Target

Un target è il sistema su cui gira un binario. Lo indichi con `-t`, nella forma `os/arch`: `linux/amd64`, `linux/arm64` o `linux/rv64`. Luna traduce ogni nome nella tripla che usa il suo compilatore. `amd64` significa `x86_64`, `arm64` significa `aarch64` e `rv64` significa `riscv64`. Un nome senza il sistema operativo, come `-t arm64`, significa Linux.

| Target | Tripla | CPU |
|---|---|---|
| `linux/amd64` | `x86_64-linux-musl` | Intel e AMD a 64 bit |
| `linux/arm64` | `aarch64-linux-musl` | ARM a 64 bit |
| `linux/rv64` | `riscv64-linux-musl` | RISC-V a 64 bit |

Windows, macOS e WebAssembly sono previsti. Indicarne uno oggi solleva un errore. Per macOS, l'errore è `E0403: macos/arm64: operating system not supported yet`.

## Binari Linux statici

Ogni target Linux usa musl, una piccola libreria C, e ogni binario è statico. Un binario porta con sé la propria libreria C, quindi non ha bisogno di `libc.so` né di un caricatore dinamico sulla macchina dove gira. L'alternativa, collegarsi alla libreria C del sistema, funziona solo sulle macchine con una versione compatibile. Luna ha scelto binari statici perché un binario compilato una volta gira su qualsiasi macchina Linux della sua CPU.

## Un bundle per target

Un target ha bisogno del suo bundle: la libreria C, le sue intestazioni e le librerie di runtime per quella CPU. Il bundle per `x86_64` arriva con la compilazione di default. Per gli altri, compila il bundle una volta sola. [Installa luna](../start/install.md) elenca i comandi.

Luna accetta solo target a 64 bit con ordinamento little-endian. Il bytecode di Lua 5.1 dipende dalla dimensione dei numeri e dall'ordine dei byte, quindi i tre target Linux sono quelli compatibili.

## Binari riproducibili

Luna dà gli stessi byte per gli stessi sorgenti. I nomi dei file dentro un binario sono relativi alla radice del progetto, e nessun timestamp o percorso di compilazione vi entra. Compila una copia di un progetto in un'altra directory, e confronta i due binari:

```sh
cp -r hello ../hello-copy
(cd ../hello-copy && luna build)
cmp dist/hello ../hello-copy/dist/hello && echo "the same bytes"
```

```text
the same bytes
```

I binari riproducibili ti permettono di verificare ciò che distribuisci. Compila il progetto tu stesso, e confronta i byte con il file che hai ricevuto.

## Più target insieme

Passa `-t` più di una volta per compilare per più target con un solo comando. Ogni binario prende il nome dal suo target:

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

Con `-o`, puoi indicare un solo target, perché un file non può contenere più programmi. Il comando in quel caso si ferma con un errore. [Il tuo primo progetto](../start/project.md) compila un target alla volta.

## Le dimensioni cambiano con la CPU

Lo stesso piccolo progetto compila in dimensioni diverse per ogni target. Misurato qui con la modalità di default `-O speed`, il progetto di [Il tuo primo progetto](../start/project.md) dà 266 KB per `linux/amd64`, 270 KB per `linux/arm64` e 221 KB per `linux/rv64`. Le modalità `-O` cambiano la dimensione su ogni target, come mostra [Esecuzione e compilazione](runtime.md).

Vedi anche: [Installa luna](../start/install.md) per i bundle dei target, e il [riferimento dei target](../reference/targets.md) per la tabella delle modalità `-O`.
