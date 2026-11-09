---
title: Libro de recetas
order: 70
---

# Libro de recetas

Cada receta resuelve un problema en unas diez a treinta líneas. El código se ejecuta tal cual, y su salida se muestra debajo.

- [Lee un archivo JSON en una tabla](readjson.md): decodifica JSON y comprueba el resultado.
- [Lee banderas y argumentos](args.md): analiza las banderas sin imprimir la ayuda ante un argumento incorrecto.
- [Reintenta una llamada con espera creciente](retry.md): espera más tiempo después de cada intento fallido.
- [Lee las últimas líneas de un archivo](tail.md): mantén en memoria solo las líneas que necesitas.
- [Sirve una carpeta de archivos](static.md): responde a las peticiones de archivos con un middleware.
- [Inserta una fila o actualízala](upsert.md): escribe una fila en una sola sentencia.
- [Ejecuta trabajo en varios hilos](workers.md): ejecuta funciones en hilos y recoge los resultados.
- [Calcula el hash de un archivo grande por partes](hashfile.md): lee y calcula el hash de un archivo de cualquier tamaño.
- [Convierte CSV a JSON](csvjson.md): convierte filas con cabecera en objetos JSON.
- [Extrae un archivo zip de forma segura](unzip.md): extrae un archivo en un directorio vacío.
- [Detente limpiamente con Ctrl-C](shutdown.md): termina un bucle al recibir una señal y cierra lo que esté abierto.
- [Limita cada cuánto se ejecuta una llamada](ratelimit.md): permite ráfagas cortas y un ritmo constante.
