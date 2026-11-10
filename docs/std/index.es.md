---
title: La biblioteca estándar
order: 60
---

# La biblioteca estándar

La biblioteca estándar, `@std`, tiene 60 módulos. Cada uno se carga con `require("@std.<nombre>")`, y `std.<nombre>` también funciona. Los módulos se agrupan por tema en las páginas de esta sección. Cada módulo documenta todas sus funciones, y cada ejemplo de su documentación se prueba.

| Módulo | Para qué sirve |
|---|---|
| [`@std.archive`] | Lee, escribe y extrae archivos `tar` y `zip`, sin dejar que un archivo hostil salga de su directorio. |
| [`@std.async`] | Tareas, grupos, canales, límites de tiempo y cancelación, sobre un solo bucle de eventos. |
| [`@std.bench`] | Benchmarks que informan el tiempo y la tasa de cada función. |
| [`@std.bit`] | Operaciones de bits sobre enteros. |
| [`@std.bytes`] | Datos binarios en cadenas: construye, lee y divide bytes. |
| [`@std.cc`] | Ejecuta los compiladores de C y C++ de luna desde un script bajo `luna run`. |
| [`@std.class`] | Clases con herencia, y comprobaciones de la clase de un objeto. |
| [`@std.cli`] | Programas de línea de comandos con opciones, comandos, ayuda y preguntas. |
| [`@std.collections`] | Mapas ordenados, conjuntos, colas, montículos, contadores y una caché LRU. |
| [`@std.color`] | Colores y estilos para la salida de la terminal, con paletas y degradados. |
| [`@std.compress`] | Compresión gzip, zlib, deflate, brotli y zstd. |
| [`@std.crypto`] | Resúmenes, claves, firmas, cifrado y derivación de claves. |
| [`@std.csv`] | Filas y registros CSV, con encabezados. |
| [`@std.datetime`] | Fechas, horas y zonas horarias de la base de datos IANA. |
| [`@std.dotenv`] | Archivos `.env` de líneas `NAME=value`. |
| [`@std.embed`] | Archivos que `luna build` incluye dentro de un binario. |
| [`@std.encoding`] | Base64, base32, base58, hexadecimal, percent y otras codificaciones de bytes. |
| [`@std.env`] | Variables de entorno, el directorio actual y los directorios habituales de un usuario. |
| [`@std.fmt`] | Formatea números, tamaños, tablas y formas plurales para personas. |
| [`@std.fs`] | Lee, escribe, lista y vigila archivos y directorios. |
| [`@std.hash`] | Hashes rápidos como CRC-32, xxHash y FNV, para tablas y sumas de verificación. |
| [`@std.html`] | Analiza HTML como lo hace un navegador, y escapa texto para él. |
| [`@std.http`] | Códigos de estado, errores y cabeceras de HTTP. |
| [`@std.i18n`] | Mensajes traducidos, con las formas plurales de cada idioma. |
| [`@std.ini`] | Archivos INI, con sus secciones y claves. |
| [`@std.int64`] | Enteros de 64 bits, que un número de Lua no puede contener con exactitud. |
| [`@std.iter`] | Iteradores sobre rangos, cadenas, tablas y listas. |
| [`@std.json`] | JSON, con JSON Lines y enteros exactos. |
| [`@std.log`] | Registros con niveles y campos, como texto o JSON. |
| [`@std.markdown`] | Markdown como árbol de sintaxis o como HTML, con front matter. |
| [`@std.math`] | Matemáticas más allá de la biblioteca math de Lua: acotar, interpolar y funciones de enteros. |
| [`@std.mime`] | El tipo MIME de un nombre de archivo, y las extensiones de un tipo. |
| [`@std.net`] | Sockets TCP y Unix, UDP, DNS y direcciones IP. |
| [`@std.password`] | Hash de contraseñas con Argon2id, y comprobaciones de hashes bcrypt. |
| [`@std.path`] | Une, divide y limpia rutas como texto, sin tocar el disco. |
| [`@std.pattern`] | Globs de nombres de archivo como `*.lua` y `**`. |
| [`@std.peg`] | Analizadores construidos con reglas, con LPeg. |
| [`@std.process`] | Ejecuta otros programas, lee su salida y se comunica con ellos mientras se ejecutan. |
| [`@std.random`] | Números aleatorios: un generador con semilla para pruebas y uno seguro para secretos. |
| [`@std.regex`] | Expresiones regulares con PCRE2 y su JIT. |
| [`@std.schema`] | Comprueba que un valor tiene la forma que indica una descripción. |
| [`@std.semver`] | Versiones semánticas: analiza, compara y busca coincidencias con rangos. |
| [`@std.serialize`] | Valores de Lua como código fuente de Lua, y de vuelta, en un orden determinista. |
| [`@std.shlex`] | Divide y une líneas de comandos como las lee un shell. |
| [`@std.signal`] | Manejadores de las señales que el sistema envía a un programa, como Ctrl-C. |
| [`@std.sql`] | Tablas declaradas en Lua, consultas, relaciones, transacciones y migraciones. |
| [`@std.sqlite`] | Una base de datos SQLite, con valores seguros por defecto. |
| [`@std.tablex`] | Funciones auxiliares para tablas: copiar, combinar, filtrar, buscar y comparar. |
| [`@std.template`] | Plantillas de texto y HTML, con salida escapada. |
| [`@std.test`] | Pruebas con grupos, casos por tabla, snapshots, espías y tiempo falso. |
| [`@std.text`] | Recorta, divide, rellena, ajusta y cambia las mayúsculas del texto. |
| [`@std.time`] | La hora actual, el reloj monótono, duraciones y pausas. |
| [`@std.tls`] | Conexiones y servidores TLS, con certificados. |
| [`@std.toml`] | Documentos TOML, como los de configuración. |
| [`@std.tty`] | Terminales: colores, cursor, tamaño de pantalla y teclas. |
| [`@std.url`] | URL como las analiza el estándar WHATWG, y cadenas de consulta. |
| [`@std.utf8`] | Texto UTF-8: caracteres, longitudes, mayúsculas, normalización y anchura. |
| [`@std.uuid`] | UUID, ULID e identificadores ordenados por tiempo. |
| [`@std.xml`] | Documentos XML: analiza, escribe y busca elementos. |
| [`@std.yaml`] | Documentos YAML, con el esquema núcleo de YAML 1.2. |

## ¿Qué módulo necesito?

- Para leer o escribir un archivo de configuración: [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] o [`@std.dotenv`]. Consulta [Leer archivos de configuración](../guides/settings.md).
- Para trabajar con archivos y directorios: [`@std.fs`] y [`@std.path`].
- Para ejecutar otro programa: [`@std.process`].
- Para crear un programa de línea de comandos: [`@std.cli`].
- Para servir o llamar HTTP: [`@std.http.server`] y [`@std.http.client`].
- Para guardar datos en una base de datos: [`@std.sqlite`] o [`@std.sql`].
- Para aplicar hash a una contraseña: [`@std.password`]. Para cifrar o firmar datos: [`@std.crypto`].
- Para ejecutar trabajo al mismo tiempo: [`@std.async`].
- Para buscar coincidencias en texto: [`@std.regex`] para expresiones regulares, o [`@std.pattern`] para nombres de archivo.
- Para trabajar con fechas y zonas horarias: [`@std.datetime`].
- Para escribir pruebas: [`@std.test`]. Para medir la velocidad: [`@std.bench`].

## Ver también

- [Guías prácticas](../guides/index.md): tareas que usan varios módulos a la vez.
- [Referencia](../reference/index.md): las opciones, las configuraciones y los códigos de luna.
