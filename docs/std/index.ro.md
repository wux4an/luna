---
title: Biblioteca standard
order: 60
---

# Biblioteca standard

Biblioteca standard, `@std`, are 60 de module. Fiecare se încarcă cu `require("@std.<name>")`, iar `std.<name>` funcționează și el. Modulele sunt grupate pe teme în paginile acestei secțiuni. Fiecare modul este documentat cu fiecare funcție, iar fiecare exemplu din documentație este testat.

| Modul | Pentru ce este |
|---|---|
| [`@std.archive`] | Citește, scrie și extrage arhive `tar` și `zip`, fără ca o arhivă ostilă să iasă din directorul ei. |
| [`@std.async`] | Taskuri, grupuri, canale, limite de timp și anulare, pe o singură buclă de evenimente. |
| [`@std.bench`] | Benchmark-uri care raportează timpul și ritmul fiecărei funcții. |
| [`@std.bit`] | Operații pe biți cu numere întregi. |
| [`@std.bytes`] | Date binare în șiruri: construiește, citește și împarte octeți. |
| [`@std.cc`] | Rulează compilatoarele C și C++ ale lui luna dintr-un script, sub `luna run`. |
| [`@std.class`] | Clase cu moștenire și verificări ale clasei unui obiect. |
| [`@std.cli`] | Programe de linie de comandă cu opțiuni, comenzi, ajutor și întrebări. |
| [`@std.collections`] | Hărți ordonate, mulțimi, cozi, heap-uri, contoare și un cache LRU. |
| [`@std.color`] | Culori și stiluri pentru ieșirea din terminal, cu palete și gradiente. |
| [`@std.compress`] | Compresie gzip, zlib, deflate, brotli și zstd. |
| [`@std.crypto`] | Digest-uri, chei, semnături, criptare și derivarea cheilor. |
| [`@std.csv`] | Rânduri și înregistrări CSV, cu antete. |
| [`@std.datetime`] | Date, ore și fusuri orare din baza de date IANA. |
| [`@std.dotenv`] | Fișiere `.env` cu linii `NAME=value`. |
| [`@std.embed`] | Fișiere pe care `luna build` le pune în interiorul unui binar. |
| [`@std.encoding`] | Base64, base32, base58, hex, procente și alte codificări ale octeților. |
| [`@std.env`] | Variabile de mediu, directorul curent și directoarele obișnuite ale unui utilizator. |
| [`@std.fmt`] | Formatează numere, dimensiuni, tabele și forme de plural pentru oameni. |
| [`@std.fs`] | Citește, scrie, listează și urmărește fișiere și directoare. |
| [`@std.hash`] | Hash-uri rapide, precum CRC-32, xxHash și FNV, pentru tabele și sume de control. |
| [`@std.html`] | Analizează HTML așa cum o face un browser și scapă textul pentru el. |
| [`@std.http`] | Coduri de stare HTTP, erori și antete. |
| [`@std.i18n`] | Mesaje traduse, cu formele de plural ale fiecărei limbi. |
| [`@std.ini`] | Fișiere INI, cu secțiunile și cheile lor. |
| [`@std.int64`] | Numere întregi pe 64 de biți, pe care un număr Lua nu le poate ține exact. |
| [`@std.iter`] | Iteratori peste intervale, șiruri, tabele și liste. |
| [`@std.json`] | JSON, cu JSON Lines și numere întregi exacte. |
| [`@std.log`] | Jurnale cu niveluri și câmpuri, ca text sau JSON. |
| [`@std.markdown`] | Markdown ca arbore sintactic sau ca HTML, cu front matter. |
| [`@std.math`] | Matematică dincolo de biblioteca math a lui Lua: limitare, interpolare și funcții pe întregi. |
| [`@std.mime`] | Tipul MIME al unui nume de fișier și extensiile unui tip. |
| [`@std.net`] | Socket-uri TCP și Unix, UDP, DNS și adrese IP. |
| [`@std.password`] | Hash-uri de parolă cu Argon2id și verificări ale hash-urilor bcrypt. |
| [`@std.path`] | Unește, împarte și curăță căi ca text, fără să atingă discul. |
| [`@std.pattern`] | Glob-uri de nume de fișiere, precum `*.lua` și `**`. |
| [`@std.peg`] | Parsere construite din reguli, cu LPeg. |
| [`@std.process`] | Rulează alte programe, citește ieșirea lor și vorbește cu ele cât rulează. |
| [`@std.random`] | Numere aleatoare: un generator cu sămânță pentru teste și unul sigur pentru secrete. |
| [`@std.regex`] | Expresii regulate cu PCRE2 și JIT-ul lui. |
| [`@std.schema`] | Verifică dacă o valoare are forma pe care o descrie o descriere. |
| [`@std.semver`] | Versiuni semantice: analizează, compară și potrivește intervale. |
| [`@std.serialize`] | Valori Lua ca cod sursă Lua, și înapoi, într-o ordine deterministă. |
| [`@std.shlex`] | Împarte și unește linii de comandă așa cum le citește un shell. |
| [`@std.signal`] | Handlere pentru semnalele pe care sistemul le trimite unui program, precum Ctrl-C. |
| [`@std.sql`] | Tabele declarate în Lua, interogări, relații, tranzacții și migrări. |
| [`@std.sqlite`] | O bază de date SQLite, cu valori implicite sigure. |
| [`@std.tablex`] | Ajutoare pentru tabele: copiere, îmbinare, filtrare, căutare și comparare. |
| [`@std.template`] | Șabloane de text și HTML, cu ieșire scăpată. |
| [`@std.test`] | Teste cu grupuri, cazuri pe tabel, snapshot-uri, spioni și timp fals. |
| [`@std.text`] | Taie, împarte, completează, înfășoară și schimbă caja textului. |
| [`@std.time`] | Ora curentă, ceasul monoton, durate și somnul. |
| [`@std.tls`] | Conexiuni și servere TLS, cu certificate. |
| [`@std.toml`] | Documente TOML, așa cum sunt folosite pentru configurare. |
| [`@std.tty`] | Terminale: culori, cursor, dimensiunea ecranului și taste. |
| [`@std.url`] | URL-uri așa cum le analizează standardul WHATWG, și șiruri de interogare. |
| [`@std.utf8`] | Text UTF-8: caractere, lungimi, caja, normalizare și lățime. |
| [`@std.uuid`] | UUID-uri, ULID-uri și identificatori ordonați după timp. |
| [`@std.xml`] | Documente XML: analizează, scrie și găsește elemente. |
| [`@std.yaml`] | Documente YAML, cu schema de bază YAML 1.2. |

## Ce modul vreau?

- Ca să citești sau să scrii un fișier de configurare: [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] sau [`@std.dotenv`]. Vezi [Citește fișiere de configurare](../guides/settings.md).
- Ca să lucrezi cu fișiere și directoare: [`@std.fs`] și [`@std.path`].
- Ca să rulezi un alt program: [`@std.process`].
- Ca să faci un program de linie de comandă: [`@std.cli`].
- Ca să servești sau să apelezi HTTP: [`@std.http.server`] și [`@std.http.client`].
- Ca să stochezi date într-o bază de date: [`@std.sqlite`] sau [`@std.sql`].
- Ca să faci hash unei parole: [`@std.password`]. Ca să criptezi sau să semnezi date: [`@std.crypto`].
- Ca să rulezi lucrul în paralel: [`@std.async`].
- Ca să potrivești text: [`@std.regex`] pentru expresii regulate, sau [`@std.pattern`] pentru nume de fișiere.
- Ca să lucrezi cu date și fusuri orare: [`@std.datetime`].
- Ca să scrii teste: [`@std.test`]. Ca să măsori viteza: [`@std.bench`].

## Vezi și

- [Ghiduri practice](../guides/index.md): sarcini care folosesc mai multe module împreună.
- [Referință](../reference/index.md): opțiunile, setările și codurile lui luna.
