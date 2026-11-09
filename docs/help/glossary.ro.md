---
title: Glosar
order: 40
---

# Glosar

Cuvintele pe care le folosește luna, cu sensul lor în documentația lunii.

| Termen | Înseamnă |
|---|---|
| binar | Un executabil pe care îl face `luna build`. Rulează un singur program, cu runtime-ul Lua în interior. |
| bytecode | Forma compilată a unui fișier Lua, pe care luna o rulează și o stochează în fiecare binar. |
| cache | Directorul în care `luna build` păstrează runtime-ul compilat și modulele @std. Vezi [Variabile de mediu](../reference/environment.md). |
| bucată (chunk) | O porțiune de cod Lua care este încărcată și rulată ca o unitate. |
| cod | Identificatorul pe care îl afișează luna la fiecare mesaj, de exemplu `E0299` sau `L1002`. Vezi [Coduri de eroare și de lint](../reference/codes.md). |
| doctest | Un exemplu dintr-un comentariu de documentație sau dintr-un ghid, pe care luna îl rulează ca test. |
| intrare | Scriptul pe care îl pornește `luna run` sau pe care `luna build` îl transformă într-un binar. |
| convenția erorilor | Modul în care o funcție din `@std` raportează un eșec: returnează `nil`, un mesaj și un cod. |
| ghid | O pagină a site-ului de documentație, scrisă în Markdown în directorul `docs/`. |
| element | O funcție, o valoare, un tip sau o metodă documentată de `luna doc`. |
| nivel | Cât de strict este un lint: `allow` este tăcut, `warn` este un avertisment, iar `deny` este o eroare. |
| lint | O verificare pe care o face `luna lint` asupra codului Lua. |
| LuaLS | Serverul de limbaj Lua pe care îl rulează luna pentru lint, formatare, documentație și suport în editoare. Vine împreună cu luna. |
| modul | Un fișier Lua pe care îl încarcă `require`, sau un modul standard din `@std`. |
| modul mixt | Un modul @std cu o API Lua peste un nucleu nativ. Nucleul face munca pe care Lua nu o poate face bine. |
| proiect | Un director cu un fișier `Luna.toml`. |
| rădăcină | Directorul unui proiect: cel mai apropiat director cu `Luna.toml`. Numele modulelor sunt relative la el. |
| script | Un fișier Lua pe care îl rulează `luna run`. |
| binar static | Un executabil care nu are nevoie de o bibliotecă partajată pe mașina unde rulează. Luna le construiește cu biblioteca C musl. |
| țintă | Sistemul de operare și procesorul pentru care este construit un binar, de exemplu `linux/arm64`. Vezi [Ținte și moduri de optimizare](../reference/targets.md). |
| sarcină | O unitate de lucru pe care o rulează [`@std.async`] în timp ce alte sarcini așteaptă. |
| triplu | O țintă scrisă ca `cpu-vendor-os-environment`, de exemplu `aarch64-unknown-linux-musl`. |
