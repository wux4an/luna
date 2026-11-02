/*
 *  _____________________________________
 * / luna/src/std/crypto/crypto_config.h \
 * |                                     |
 * | TF-PSA-Crypto configuration for     |
 * | @std.crypto                         |
 * |                                     |
 * | License: MPL 2.0                    |
 * |                                     |
 * \ Copyright (c) 2026 wux4an           /
 *  -------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef PSA_CRYPTO_CONFIG_H
#define PSA_CRYPTO_CONFIG_H

/* TF-PSA-Crypto's configuration for @std.crypto (internals/specs/std-crypto.md).
 * scripts/deps.lock copies this file over the library's
 * psa/crypto_config.h. Only what @std.crypto uses is enabled, so binaries
 * that use the module carry nothing else; every option not listed here is
 * off. The format follows TF-PSA-Crypto 1.x's include/psa/crypto_config.h.
 */
#define TF_PSA_CRYPTO_CONFIG_VERSION 0x01000000

/* --- mechanisms (PSA API) ------------------------------------------------- */

/* Hashes: MD5 and SHA-1 only as legacy checksums, never for new secrets. */
#define PSA_WANT_ALG_MD5 1
#define PSA_WANT_ALG_SHA_1 1
#define PSA_WANT_ALG_SHA_224 1
#define PSA_WANT_ALG_SHA_256 1
#define PSA_WANT_ALG_SHA_384 1
#define PSA_WANT_ALG_SHA_512 1
#define PSA_WANT_ALG_SHA3_224 1
#define PSA_WANT_ALG_SHA3_256 1
#define PSA_WANT_ALG_SHA3_384 1
#define PSA_WANT_ALG_SHA3_512 1

/* MACs and key derivation. */
#define PSA_WANT_ALG_HMAC 1
#define PSA_WANT_ALG_HKDF 1
#define PSA_WANT_ALG_PBKDF2_HMAC 1
#define PSA_WANT_KEY_TYPE_HMAC 1
#define PSA_WANT_KEY_TYPE_DERIVE 1
#define PSA_WANT_KEY_TYPE_PASSWORD 1
#define PSA_WANT_KEY_TYPE_RAW_DATA 1

/* Authenticated encryption (XChaCha20-Poly1305 is Monocypher's). No
 * unauthenticated mode is enabled. */
#define PSA_WANT_ALG_CHACHA20_POLY1305 1
#define PSA_WANT_ALG_GCM 1
#define PSA_WANT_KEY_TYPE_CHACHA20 1
#define PSA_WANT_KEY_TYPE_AES 1

/* Signatures and key files. ECDSA signs deterministically (RFC 6979);
 * keys are P-256 (generated), P-384 and P-521 (loaded) and RSA. Ed25519 and
 * X25519 are Monocypher's. */
#define PSA_WANT_ALG_ECDSA 1
#define PSA_WANT_ALG_DETERMINISTIC_ECDSA 1
#define PSA_WANT_ECC_SECP_R1_256 1
#define PSA_WANT_ECC_SECP_R1_384 1
#define PSA_WANT_ECC_SECP_R1_521 1
#define PSA_WANT_KEY_TYPE_ECC_PUBLIC_KEY 1
#define PSA_WANT_KEY_TYPE_ECC_KEY_PAIR_BASIC 1
#define PSA_WANT_KEY_TYPE_ECC_KEY_PAIR_IMPORT 1
#define PSA_WANT_KEY_TYPE_ECC_KEY_PAIR_EXPORT 1
#define PSA_WANT_KEY_TYPE_ECC_KEY_PAIR_GENERATE 1
#define PSA_WANT_ALG_RSA_PSS 1
#define PSA_WANT_ALG_RSA_PKCS1V15_SIGN 1
#define PSA_WANT_ALG_RSA_OAEP 1
#define PSA_WANT_KEY_TYPE_RSA_PUBLIC_KEY 1
#define PSA_WANT_KEY_TYPE_RSA_KEY_PAIR_BASIC 1
#define PSA_WANT_KEY_TYPE_RSA_KEY_PAIR_IMPORT 1
#define PSA_WANT_KEY_TYPE_RSA_KEY_PAIR_EXPORT 1
#define PSA_WANT_KEY_TYPE_RSA_KEY_PAIR_GENERATE 1

/* PEM/DER keys: PKCS#1, SEC1, PKCS#8 (encrypted with PBES2: its AES-CBC is
 * used only to decrypt key files, never offered as an API) and
 * SubjectPublicKeyInfo. */
#define MBEDTLS_PK_C
#define MBEDTLS_PK_PARSE_C
#define MBEDTLS_PK_WRITE_C
#define MBEDTLS_PEM_PARSE_C
#define MBEDTLS_PEM_WRITE_C
#define MBEDTLS_BASE64_C
#define MBEDTLS_ASN1_PARSE_C
#define MBEDTLS_ASN1_WRITE_C
#define MBEDTLS_PKCS5_C
#define PSA_WANT_ALG_CBC_NO_PADDING 1
#define PSA_WANT_ALG_CBC_PKCS7 1

/* --- platform --------------------------------------------------------------- */

#define MBEDTLS_PLATFORM_C
#define MBEDTLS_PSA_CRYPTO_C
#define MBEDTLS_PSA_KEY_STORE_DYNAMIC

/* Randomness: getrandom(2), a cryptographic-quality generator, through
 * mbedtls_psa_external_get_random() in src/std/crypto/native.c; no DRBG and
 * no entropy module in the library. */
#define MBEDTLS_PSA_CRYPTO_EXTERNAL_RNG

/* Keys only live in memory for one call: no key storage, no file system,
 * no threads (each Lua state calls from one thread). */

#endif

/* For @std.tls (Mbed TLS's TLS layer): ECDHE with X25519 besides the NIST
 * curves above, TLS 1.3's HKDF steps and TLS 1.2's PRF. */
#define PSA_WANT_ALG_ECDH 1
#define PSA_WANT_ECC_MONTGOMERY_255 1
#define PSA_WANT_KEY_TYPE_ECC_KEY_PAIR_DERIVE 1
#define PSA_WANT_ALG_HKDF_EXTRACT 1
#define PSA_WANT_ALG_HKDF_EXPAND 1
#define PSA_WANT_ALG_TLS12_PRF 1
/* The clock: without MBEDTLS_HAVE_TIME_DATE, X.509 never checks validity
 * dates (an expired certificate would pass). Tickets need the time too. */
#define MBEDTLS_HAVE_TIME
#define MBEDTLS_HAVE_TIME_DATE

/* Thread-safe: async.thread may use @std.crypto from several threads
 * (internals/specs/std-async.md, decision 27). */
#define MBEDTLS_THREADING_C
#define MBEDTLS_THREADING_PTHREAD
