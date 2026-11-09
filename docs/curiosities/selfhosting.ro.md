---
title: Luna se construiește singură
order: 10
---

# Luna se construiește singură

Luna este scrisă în Lua și C, iar în interior conține un compilator C și C++. Deci luna se poate construi singură. Această pagină explică cum funcționează lanțul și de ce luna îl verifică la fiecare bootstrap.

## Trei generații

Prima lună are nevoie de un compilator, iar luna nu se poate compila pe sine înainte să existe. Deci lanțul pornește din afară, iar fiecare generație construiește următoarea.

1. **Generația 0** este construită într-un container Docker cu Alpine Linux. Containerul construiește linkerul LLD și părțile backend-ului pe care le leagă luna. Apoi construiește un `luna` care conține doar compilatorul, fără Lua. Acesta este singurul pas care folosește un compilator pe care luna însăși nu l-a construit.
2. **Generația 1** este construită de xmake. Compilează întreaga lună, codul Lua și modulele `@std`, cu generația 0. Rezultatul este `./luna`, executabilul pe care îl folosești.
3. **Generațiile 2 și 3** sunt construite de luna. `./luna` construiește generația 2 din aceleași surse, iar generația 2 construiește generația 3.

## Verificarea de bootstrap

`xmake bootstrap` rulează pașii doi și trei fără Docker și fără nicio unealtă din sistemul tău. Construiește generația 2 din `./luna`, apoi generația 3 din generația 2. Compară cele două fișiere după hash-urile lor SHA-256:

- Dacă diferă, construirea eșuează cu `self-hosting NOT reproducible: gen 2 != gen 3`.
- Dacă se potrivesc, afișează `fixed point: gen 2 == gen 3 byte for byte`. Apoi rulează testele rapide cu generația 3, deci testele verifică compilatorul pe care l-a produs lanțul.

Numele *punct fix* vine din matematică. Un compilator este într-un punct fix când compilarea lui însuși dă din nou același compilator.

## De ce contează verificarea

Dacă compilatorul ar avea o eroare care schimbă propriul rezultat, generațiile 2 și 3 ar diferi, iar verificarea ar prinde-o. Când se potrivesc, lanțul arată două lucruri. Luna se poate construi singură fără nimic din afară, iar rezultatul ei depinde doar de surse și de steaguri.

## Alternativa

Luna ar putea livra un compilator precompilat și ar putea construi din el. Asta ar fi mai rapid, dar primul compilator ar fi un fișier pe care nu îl poate verifica nimeni. În schimb, luna construiește generația 0 din surse fixate, deci fiecare versiune a lanțului poate fi reconstruită de tine.

Vezi și: [Un compilator C în interior](compiler.md) pentru ce conține compilatorul și [Un singur binar](../concepts/binary.md) pentru motivul pentru care binarul este mare.
