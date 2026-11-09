---
title: Un sol binari
order: 10
---

# Un sol binari

Luna és un sol executable. Conté la màquina virtual de Lua 5.1, la biblioteca estàndard, la línia d'ordres i un compilador complet de C i de C++. El compilador és Clang, amb LLVM per a la generació de codi i LLD per a l'enllaç. El fitxer ocupa uns 257 MiB, i la major part és el compilador.

Luna es construeix en dues capes. La capa frontal és C i Lua: la VM, els mòduls `@std` i les ordres. La capa posterior és C++: el compilador, construït una vegada a partir de codi font fixat. Les dues capes es comuniquen per una petita interfície de C que passa llistes d'arguments simples. Cap tipus de C++ creua aquesta interfície.

## Per què no hi ha eines del sistema

Luna mai crida un programa instal·lat a la teva màquina. No necessita `cc`, `ld`, `ar` ni un `PATH`. Ho pots comprovar executant el compilador amb un entorn buit:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

El compilador dins de luna planifica el seu treball de la mateixa manera que Clang. Cada pas de compilació torna a executar luna, en un mode que compila un fitxer. El pas d'enllaç executa LLD, que també és dins de luna. El compilador mai executa cap altre programa.

L'alternativa és el disseny habitual, en què un driver de compilació crida el `cc`, el `ld` i el `ar` del sistema. Aquest disseny dona un executable petit, i fa servir les eines que ja tens. També vol dir que la sortida depèn del que hi ha instal·lat, i que cada màquina ha de tenir les versions correctes abans de compilar res. Luna va triar l'altra opció. Els mateixos fonts donen els mateixos bytes, sigui quin sigui el camí del projecte o el directori des d'on compiles.

## El cost

L'executable és gran. El construeixes una vegada, a partir del codi font, amb xmake i Docker. Després, no necessita res més per funcionar: guarda'l amb el seu directori `lib/` i funciona. La primera compilació d'un programa per a un objectiu pot trigar minuts, perquè luna compila cada mòdul estàndard que el programa fa servir per a aquell objectiu. Les compilacions posteriors reutilitzen la memòria cau.

## Les parts del binari

- **La VM i les ordres.** L'ordre `luna` és un programa de Lua construït sobre `@std.cli`, de manera que l'ajuda i els errors coincideixen amb els de la biblioteca estàndard.
- **El compilador.** `luna cc` i `luna c++` accepten les opcions de Clang. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` i `readelf` són les eines de LLVM amb els mateixos arguments.
- **Les dades.** Els paquets d'objectius, amb la biblioteca de C i les capçaleres de cada objectiu, són fitxers al costat de l'executable, a `lib/luna/`. Luna els troba a partir de la seva pròpia ubicació, de manera que un enllaç simbòlic a `luna` també funciona.

Vegeu també: [Executar i compilar](runtime.md) per a com el teu programa es converteix en un binari, i [Un compilador de C a dins](../curiosities/compiler.md) per al compilador.
