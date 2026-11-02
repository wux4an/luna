/*
 *  _______________________________________
 * / luna/src/std/crypto/mbedtls_config.h  \
 * |                                       |
 * | Mbed TLS's configuration for @std.tls |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */


/* Mbed TLS's configuration for @std.tls (internals/specs/std-tls.md), copied over
 * the library's mbedtls/mbedtls_config.h by scripts/deps.lock's overlay. The
 * crypto underneath is TF-PSA-Crypto's, configured by crypto_config.h.
 *
 * TLS 1.2 and 1.3, clients and servers, ECDHE only (no static RSA, no PSK
 * without forward secrecy), AEAD only (tls.c lists the suites), no
 * renegotiation, no DTLS, no CRL. Certificates and signing requests are
 * written too (tls.certificate, tls.csr: ACME's needs).
 * Nothing that opens sockets of its own: luna's BIO callbacks do the I/O. */

#define MBEDTLS_CONFIG_VERSION 0x04000000

#define MBEDTLS_ERROR_C
#define MBEDTLS_VERSION_C

#define MBEDTLS_KEY_EXCHANGE_ECDHE_ECDSA_ENABLED
#define MBEDTLS_KEY_EXCHANGE_ECDHE_RSA_ENABLED

#define MBEDTLS_SSL_TLS_C
#define MBEDTLS_SSL_CLI_C
#define MBEDTLS_SSL_SRV_C
#define MBEDTLS_SSL_PROTO_TLS1_2
#define MBEDTLS_SSL_PROTO_TLS1_3
#define MBEDTLS_SSL_TLS1_3_COMPATIBILITY_MODE
#define MBEDTLS_SSL_TLS1_3_KEY_EXCHANGE_MODE_EPHEMERAL_ENABLED
#define MBEDTLS_SSL_TLS1_3_KEY_EXCHANGE_MODE_PSK_EPHEMERAL_ENABLED
#define MBEDTLS_SSL_ALL_ALERT_MESSAGES
#define MBEDTLS_SSL_ALPN
#define MBEDTLS_SSL_SERVER_NAME_INDICATION
#define MBEDTLS_SSL_EXTENDED_MASTER_SECRET
#define MBEDTLS_SSL_KEEP_PEER_CERTIFICATE
#define MBEDTLS_SSL_SESSION_TICKETS
#define MBEDTLS_SSL_TICKET_C

#define MBEDTLS_X509_USE_C
#define MBEDTLS_X509_CRT_PARSE_C
#define MBEDTLS_X509_RSASSA_PSS_SUPPORT
#define MBEDTLS_X509_CREATE_C
#define MBEDTLS_X509_CRT_WRITE_C
#define MBEDTLS_X509_CSR_WRITE_C
#define MBEDTLS_X509_CSR_PARSE_C
