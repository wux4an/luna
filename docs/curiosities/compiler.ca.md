---
title: Un compilador de C a dins
order: 30
---

# Un compilador de C a dins

`luna cc` és un compilador de C complet, i `luna c++` és un compilador de C++ complet. Tots dos són Clang. L'enllaçador és LLD. Tots dos són dins de l'executable `luna`, de manera que s'executen amb un entorn buit i no necessiten `PATH`:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

Les versions són les que va fer servir luna per compilar-se:

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

La línia de Clang diu `Alpine` perquè el compilador es compila a partir del codi font de LLVM d'Alpine Linux. Luna fixa la versió exacta a `scripts/alpine.lock`.

## Com funcionen les peces

El driver de Clang treballa en dos passos. Converteix les teves opcions en una llista de tasques, i executa cada tasca. Luna manté els dos passos dins de si mateix:

- **Les tasques de compilació** tornen a executar luna, amb una opció que li diu que compili un fitxer. Un error en una compilació atura només aquella tasca, i cada tasca comença amb un estat global net, com ho faria un Clang separat.
- **La tasca d'enllaç** executa LLD, que també és dins de luna.

El compilador mai no executa cap programa que no sigui ell mateix. Aquesta és la regla que fa possible [un sol binari](../concepts/binary.md): no es crida res de la teva màquina.

## Els valors per defecte són en un fitxer

Els valors per defecte de cada objectiu són en un fitxer de configuració de Clang, `luna.cfg`, dins del paquet de l'objectiu. El seu camí es mostra a la sortida de `luna cc --version`. Per a `x86_64` fixa el sysroot, que conté la biblioteca de C i les seves capçaleres. Selecciona compiler-rt i libunwind com a biblioteques de runtime, libc++ com a biblioteca de C++, LLD com a enllaçador i l'enllaç estàtic. Pots llegir el fitxer per veure exactament què fa servir una compilació.

## Les altres eines

Luna també conté les eines de LLVM que acompanyen un compilador, amb els mateixos arguments que els seus programes originals:

- `ar` crea biblioteques estàtiques, i `ranlib` les indexa.
- `nm` llista els símbols d'un fitxer objecte.
- `objcopy` i `strip` modifiquen fitxers objecte.
- `readelf` mostra l'estructura d'un fitxer ELF, com `luna readelf -h dist/hello`.

## Què no pot fer un binari estàtic

Un binari estàtic no té carregador dinàmic, de manera que alguns sanitizers no hi poden executar. Luna els rebutja quan els demanes:

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

El sanitizer de comportament indefinit, `-fsanitize=undefined`, funciona, i també ho fan la cobertura i les opcions de perfilat.

Vegeu també: [Autocompilació](selfhosting.md), on el compilador es construeix a si mateix.
