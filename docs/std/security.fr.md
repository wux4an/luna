---
title: Sécurité
order: 100
---

# Sécurité

Ces modules gardent les mots de passe et les données en sécurité. Utilisez-les plutôt que votre propre code pour chacune de ces tâches.

| Module | À quoi il sert |
|---|---|
| [`@std.password`] | Hachage de mots de passe avec Argon2id, et vérification de hachages bcrypt. |
| [`@std.crypto`] | Empreintes, HMAC, clés, signatures, chiffrement et dérivation de clés. |
| [`@std.hash`] | Hachages rapides comme CRC-32 et xxHash. Ils ne servent ni aux mots de passe ni aux secrets. |
| [`@std.tls`] | Connexions et serveurs TLS, avec certificats. |

Utilisez [`@std.hash`] seulement pour les sommes de contrôle et les tables. Une somme de contrôle montre que des données ont changé par accident. Elle n'arrête pas un attaquant, et [`@std.crypto`] propose les empreintes qui le font.

## Voir aussi

- [Hacher des mots de passe et chiffrer des données](../guides/secrets.md) : les modules de sécurité en pratique.
