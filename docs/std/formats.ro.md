---
title: Formate de date
order: 20
---

# Formate de date

Aceste module citesc și scriu formatele pe care le schimbă și le stochează programele. Fiecare citește un text în valori Lua și scrie înapoi valori Lua în text.

| Modul | Pentru ce este |
|---|---|
| [`@std.json`] | JSON, cu JSON Lines și numere întregi exacte. |
| [`@std.toml`] | Documente TOML, așa cum sunt folosite în fișierele de configurare. |
| [`@std.yaml`] | Documente YAML, cu schema de bază YAML 1.2. |
| [`@std.xml`] | Documente XML: le analizează, le scrie și găsește elemente. |
| [`@std.ini`] | Fișiere INI, cu secțiunile și cheile lor. |
| [`@std.csv`] | Rânduri și înregistrări CSV, cu un rând de antet. |
| [`@std.dotenv`] | Fișiere `.env` cu linii `NAME=value`. |
| [`@std.serialize`] | Valori Lua ca cod sursă Lua, și înapoi, într-o ordine deterministă. |
| [`@std.schema`] | Verifică dacă o valoare are forma pe care o dă o descriere. |
| [`@std.markdown`] | Markdown ca arbore sintactic sau ca HTML, cu front matter. |
| [`@std.html`] | Analizează HTML așa cum o face un browser și scapă textul pentru o pagină HTML. |

Decodarea unui text care nu este valid întoarce `nil`, un mesaj și un cod. Codificarea unei valori pe care formatul nu o poate ține ridică o eroare. De exemplu, [`json.encode`] refuză `math.huge`, pentru că JSON nu are infinit.

## Vezi și

- [Citește fișiere de configurare](../guides/settings.md): citirea fișierelor TOML, YAML, JSON și `.env`.
- [Analizează text](../guides/parsing.md): citirea CSV și Markdown.
