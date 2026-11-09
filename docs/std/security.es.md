---
title: Seguridad
order: 100
---

# Seguridad

Estos módulos mantienen seguras las contraseñas y los datos. Úsalos en lugar de tu propio código para cada una de estas tareas.

| Módulo | Para qué sirve |
|---|---|
| [`@std.password`] | Hash de contraseñas con Argon2id, y comprobaciones de hashes bcrypt. |
| [`@std.crypto`] | Resúmenes, HMAC, claves, firmas, cifrado y derivación de claves. |
| [`@std.hash`] | Hashes rápidos como CRC-32 y xxHash. No sirven para contraseñas ni secretos. |
| [`@std.tls`] | Conexiones y servidores TLS, con certificados. |

Usa [`@std.hash`] solo para sumas de verificación y tablas. Una suma de verificación muestra que los datos cambiaron por accidente. No detiene a un atacante, y [`@std.crypto`] tiene los resúmenes que sí lo hacen.

## Ver también

- [Aplica hash a contraseñas y cifra datos](../guides/secrets.md): los módulos de seguridad en la práctica.
