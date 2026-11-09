---
title: Repornește la fiecare salvare
order: 10
---

# Repornește la fiecare salvare

`luna run --watch` repornește un script când se schimbă un fișier pe care scriptul l-a încărcat. `luna test --watch` rulează din nou fișierele de test afectate, în același fel. Folosește-le cât timp schimbi codul, ca ieșirea să corespundă mereu fișierelor de pe disc.

## Repornește un script

Pornește scriptul cu `--watch`:

```sh
luna run --watch app.lua
```

Luna rulează scriptul, apoi așteaptă. Când salvezi un fișier pe care scriptul l-a încărcat, luna rulează scriptul din nou. Apasă `Ctrl-C` ca să oprești watcher-ul. Așa arată o sesiune după o salvare care schimbă `app.lua`:

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

Dacă scriptul eșuează, luna afișează eroarea și continuă să urmărească. Salvează corecția, iar luna rulează scriptul din nou.

## Rulează intrarea proiectului

Într-un proiect, lasă fișierul la o parte. Luna rulează intrarea din `[build] entry`, care implicit este `src/main.lua`:

```sh
luna run --watch
```

Luna repornește scriptul și când se schimbă `Luna.toml`.

## Golește ecranul înainte de fiecare rulare

Adaugă `--clear` ca fiecare rulare să înceapă pe un ecran gol:

```sh
luna run --watch --clear
```

## Rulează testele la fiecare salvare

`luna test --watch` rulează fișierele de test o dată. După aceea, rulează din nou doar fișierele de test care încarcă un fișier schimbat, precum și fișierele de test adăugate:

```sh
luna test --watch
```

Adaugă `--clear` în același fel: `luna test --watch --clear`.

## Ce poate merge greșit

- O schimbare a unui fișier pe care scriptul nu îl încarcă nu îl repornește. Luna urmărește modulele Lua pe care scriptul le încarcă cu `require`, și fișierele pe care le citește [`@std.embed`]. Un fișier pe care scriptul îl deschide cu [`@std.fs`] nu este urmărit.
- Un fișier de test care nu încarcă un fișier schimbat nu rulează din nou.

## Vezi și

- [Organizează și filtrează testele](tests.md): opțiunile lui `luna test`.
- [Citește, scrie și urmărește fișiere](files.md): urmărirea unui director din propriul cod.
