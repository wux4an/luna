---
title: La biblioteca estàndard
order: 60
---

# La biblioteca estàndard

La biblioteca estàndard, `@std`, té 60 mòduls. Cada un es carrega amb `require("@std.<name>")`, i `std.<name>` també funciona. Els mòduls estan agrupats per tema a les pàgines d'aquesta secció. Cada mòdul està documentat amb cada funció, i cada exemple de la seva documentació es prova.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.archive`] | Llegir, escriure i extreure arxius `tar` i `zip`, sense deixar que un arxiu hostil surti del seu directori. |
| [`@std.async`] | Tasques, grups, canals, temps límit i cancel·lació, sobre un sol bucle d'esdeveniments. |
| [`@std.bench`] | Punts de referència que informen del temps i de la velocitat de cada funció. |
| [`@std.bit`] | Operacions de bits sobre enters. |
| [`@std.bytes`] | Dades binàries en cadenes: construir, llegir i partir bytes. |
| [`@std.cc`] | Executar els compiladors de C i C++ de luna des d'un script sota `luna run`. |
| [`@std.class`] | Classes amb herència, i comprovacions de la classe d'un objecte. |
| [`@std.cli`] | Programes de línia de comandes amb opcions, comandes, ajuda i preguntes. |
| [`@std.collections`] | Mapes ordenats, conjunts, cues, piles, comptadors i una memòria cau LRU. |
| [`@std.color`] | Colors i estils per a la sortida del terminal, amb paletes i degradats. |
| [`@std.compress`] | Compressió gzip, zlib, deflate, brotli i zstd. |
| [`@std.crypto`] | Resums, claus, signatures, xifrat i derivació de claus. |
| [`@std.csv`] | Files i registres CSV, amb capçaleres. |
| [`@std.datetime`] | Dates, hores i fusos horaris de la base de dades IANA. |
| [`@std.dotenv`] | Fitxers `.env` de línies `NAME=value`. |
| [`@std.embed`] | Fitxers que `luna build` posa dins d'un binari. |
| [`@std.encoding`] | Base64, base32, base58, hexadecimal, percent i altres codificacions de bytes. |
| [`@std.env`] | Variables d'entorn, el directori actual i els directoris habituals d'un usuari. |
| [`@std.fmt`] | Formatar nombres, mides, taules i formes plurals per a persones. |
| [`@std.fs`] | Llegir, escriure, llistar i vigilar fitxers i directoris. |
| [`@std.hash`] | Funcions de dispersió ràpides, com CRC-32, xxHash i FNV, per a taules i sumes de verificació. |
| [`@std.html`] | Analitzar HTML com ho fa un navegador, i escapar-hi el text. |
| [`@std.http`] | Codis d'estat HTTP, errors i capçaleres. |
| [`@std.i18n`] | Missatges traduïts, amb les formes plurals de cada idioma. |
| [`@std.ini`] | Fitxers INI, amb les seves seccions i claus. |
| [`@std.int64`] | Enters de 64 bits, que un nombre de Lua no pot contenir exactament. |
| [`@std.iter`] | Iteradors sobre rangs, cadenes, taules i llistes. |
| [`@std.json`] | JSON, amb JSON Lines i enters exactes. |
| [`@std.log`] | Registres amb nivells i camps, com a text o JSON. |
| [`@std.markdown`] | Markdown com a arbre de sintaxi o com a HTML, amb metadades inicials. |
| [`@std.math`] | Matemàtiques més enllà de la biblioteca math de Lua: limitar, interpolar i funcions d'enters. |
| [`@std.mime`] | El tipus MIME d'un nom de fitxer, i les extensions d'un tipus. |
| [`@std.net`] | Sockets TCP i Unix, UDP, DNS i adreces IP. |
| [`@std.password`] | Resum de contrasenyes amb Argon2id, i comprovacions de resums bcrypt. |
| [`@std.path`] | Unir, partir i netejar rutes com a text, sense tocar el disc. |
| [`@std.pattern`] | Patrons de noms de fitxer com `*.lua` i `**`. |
| [`@std.peg`] | Analitzadors construïts amb regles, amb LPeg. |
| [`@std.process`] | Executar altres programes, llegir la seva sortida i parlar-hi mentre s'executen. |
| [`@std.random`] | Nombres aleatoris: un generador amb llavor per a proves i un de segur per a secrets. |
| [`@std.regex`] | Expressions regulars amb PCRE2 i el seu JIT. |
| [`@std.schema`] | Comprovar que un valor té la forma que dona una descripció. |
| [`@std.semver`] | Versions semàntiques: analitzar, comparar i comparar rangs. |
| [`@std.serialize`] | Valors de Lua com a codi Lua, i a l'inrevés, en un ordre determinista. |
| [`@std.shlex`] | Partir i unir línies de comandes com les llegeix una shell. |
| [`@std.signal`] | Gestors dels senyals que el sistema envia a un programa, com Ctrl-C. |
| [`@std.sql`] | Taules declarades en Lua, consultes, relacions, transaccions i migracions. |
| [`@std.sqlite`] | Una base de dades SQLite, amb valors per defecte segurs. |
| [`@std.tablex`] | Ajudants per a taules: copiar, fusionar, filtrar, buscar i comparar. |
| [`@std.template`] | Plantilles de text i HTML, amb sortida escapada. |
| [`@std.test`] | Proves amb grups, casos per taula, instantànies, espies i temps fictici. |
| [`@std.text`] | Retallar, partir, omplir, ajustar i canviar les majúscules del text. |
| [`@std.time`] | L'hora actual, el rellotge monotònic, durades i pausa. |
| [`@std.tls`] | Connexions i servidors TLS, amb certificats. |
| [`@std.toml`] | Documents TOML, com els que s'usen per a la configuració. |
| [`@std.tty`] | Terminals: colors, cursor, mida de la pantalla i tecles. |
| [`@std.url`] | URL tal com els analitza l'estàndard WHATWG, i cadenes de consulta. |
| [`@std.utf8`] | Text UTF-8: caràcters, longituds, majúscules, normalització i amplada. |
| [`@std.uuid`] | UUID, ULID i identificadors ordenats pel temps. |
| [`@std.xml`] | Documents XML: analitzar, escriure i buscar elements. |
| [`@std.yaml`] | Documents YAML, amb el nucli del esquema YAML 1.2. |

## Quin mòdul vull?

- Per llegir o escriure un fitxer de configuració: [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] o [`@std.dotenv`]. Vegeu [Llegir fitxers de configuració](../guides/settings.md).
- Per treballar amb fitxers i carpetes: [`@std.fs`] i [`@std.path`].
- Per executar un altre programa: [`@std.process`].
- Per fer un programa de línia de comandes: [`@std.cli`].
- Per servir o cridar HTTP: [`@std.http.server`] i [`@std.http.client`].
- Per guardar dades en una base de dades: [`@std.sqlite`] o [`@std.sql`].
- Per resumir una contrasenya: [`@std.password`]. Per xifrar o signar dades: [`@std.crypto`].
- Per executar feines alhora: [`@std.async`].
- Per buscar text: [`@std.regex`] per a expressions regulars, o [`@std.pattern`] per a noms de fitxer.
- Per treballar amb dates i fusos horaris: [`@std.datetime`].
- Per escriure proves: [`@std.test`]. Per mesurar la velocitat: [`@std.bench`].

## Vegeu també

- [Guies pràctiques](../guides/index.md): tasques que fan servir diversos mòduls junts.
- [Referència](../reference/index.md): les opcions, la configuració i els codis de luna.
