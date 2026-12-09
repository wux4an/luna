/*
 *  ______________________________________
 * / luna/src/std/crypto/tls.c            \
 * |                                      |
 * | @std.crypto core: the TLS part (Mbed |
 * | TLS)                                 |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"
#include "std/errors.h"

#include "lauxlib.h"

#ifdef _WIN32
#include "std/winposix.h"
#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <arpa/inet.h>
#endif
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#ifndef _WIN32
#include <sys/socket.h>
#endif
#include <unistd.h>

#include "mbedtls/error.h" /* deps/mbedtls (Mbed TLS, configured by mbedtls_config.h) */
#include "mbedtls/net_sockets.h"
#include "mbedtls/ssl.h"
#include "mbedtls/ssl_ticket.h"
#include "mbedtls/x509_crt.h"
#include "mbedtls/x509_csr.h"
#include "mbedtls/pem.h"
#include "psa/crypto.h"

/* The TLS part of @std.crypto's core (internals/specs/std-tls.md): a part of its
 * own (@std.crypto.native.tls, luaopen_std_crypto_native_tls), so a binary
 * that only hashes carries no Mbed TLS. @std.tls (tls.lua) drives it.
 *
 * A configuration (`core.config`) holds Mbed TLS's mbedtls_ssl_config, its
 * certificates and keys; a connection (`config:conn`) one mbedtls_ssl_context
 * over a non-blocking descriptor of @std.net. Every step answers instead of
 * blocking: data or a count, false and the readiness to wait for ("r" or
 * "w"), or nil, message, code. tls.lua waits through @std.net. */

#define CONFIG_META "luna.tls.config"
#define CONN_META "luna.tls.conn"

/* A record's plaintext is at most 16 KiB: one read never gives more. */
#define READ_MAX 16384

/* TLS 1.3, then TLS 1.2 with ECDHE and an AEAD only (no CBC, no RSA key
 * exchange, nothing without forward secrecy). */
static const int ciphersuites[] = {
    MBEDTLS_TLS1_3_AES_128_GCM_SHA256,
    MBEDTLS_TLS1_3_AES_256_GCM_SHA384,
    MBEDTLS_TLS1_3_CHACHA20_POLY1305_SHA256,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
    MBEDTLS_TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
    MBEDTLS_TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
    MBEDTLS_TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    0,
};

static const uint16_t groups[] = {
    MBEDTLS_SSL_IANA_TLS_GROUP_X25519,
    MBEDTLS_SSL_IANA_TLS_GROUP_SECP256R1,
    MBEDTLS_SSL_IANA_TLS_GROUP_SECP384R1,
    MBEDTLS_SSL_IANA_TLS_GROUP_SECP521R1,
    MBEDTLS_SSL_IANA_TLS_GROUP_NONE,
};

/* --- the roots --------------------------------------------------------------- */

/* Mozilla's roots as certifi publishes them (deps/cacert, scripts/deps.lock):
 * the fallback when the system has no store. NUL-terminated for the PEM
 * parser. */
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wc23-extensions"
static const unsigned char bundled_roots[] = {
#embed "deps/cacert/cacert.pem"
    , 0};
#pragma clang diagnostic pop

static const char *const system_stores[] = {
    "/etc/ssl/certs/ca-certificates.crt", /* Debian, Ubuntu, Arch, Alpine, NixOS */
    "/etc/pki/tls/certs/ca-bundle.crt",   /* Fedora, RHEL */
    "/etc/ssl/ca-bundle.pem",             /* openSUSE */
    "/etc/ssl/cert.pem",                  /* Alpine, macOS, BSDs */
    NULL,
};

/* Parsed once per process, shared read-only by every configuration of every
 * thread, never freed. */
static pthread_once_t roots_once = PTHREAD_ONCE_INIT;
static mbedtls_x509_crt roots;
static int roots_count;
static char roots_source[256];

/* The whole of a file, NUL-terminated, or NULL. At most 16 MiB: a store is
 * a few hundred KiB. */
static unsigned char *read_file(const char *path, size_t *length) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return NULL;
    size_t size = 0, capacity = 1 << 18;
    unsigned char *data = malloc(capacity + 1);
    while (data) {
        if (size == capacity) {
            if (capacity >= (16u << 20)) {
                free(data);
                data = NULL;
                break;
            }
            capacity *= 2;
            unsigned char *grown = realloc(data, capacity + 1);
            if (!grown) {
                free(data);
                data = NULL;
                break;
            }
            data = grown;
        }
        ssize_t got = read(fd, data + size, capacity - size);
        if (got < 0 && errno == EINTR)
            continue;
        if (got < 0) {
            free(data);
            data = NULL;
            break;
        }
        if (got == 0)
            break;
        size += (size_t)got;
    }
    close(fd);
    if (data) {
        data[size] = 0;
        *length = size;
    }
    return data;
}

/* Certificates of a store that Mbed TLS cannot parse (an algorithm it does
 * not have) are skipped: the rest still count. */
static int load_store(const char *path) {
    size_t length;
    unsigned char *data = read_file(path, &length);
    if (!data)
        return 0;
    mbedtls_x509_crt_init(&roots);
    int r = mbedtls_x509_crt_parse(&roots, data, length + 1);
    free(data);
    int count = 0;
    for (const mbedtls_x509_crt *c = &roots; c && c->raw.len; c = c->next)
        ++count;
    if (r < 0 || count == 0) {
        mbedtls_x509_crt_free(&roots);
        return 0;
    }
    roots_count = count;
    snprintf(roots_source, sizeof roots_source, "%s", path);
    return 1;
}

static void load_roots(void) {
    const char *file = getenv("SSL_CERT_FILE");
    if (file && *file && load_store(file))
        return;
    for (const char *const *store = system_stores; *store; ++store)
        if (load_store(*store))
            return;
    mbedtls_x509_crt_init(&roots);
    mbedtls_x509_crt_parse(&roots, bundled_roots, sizeof bundled_roots);
    roots_count = 0;
    for (const mbedtls_x509_crt *c = &roots; c && c->raw.len; c = c->next)
        ++roots_count;
    snprintf(roots_source, sizeof roots_source, "bundled");
}

/* core.roots() -> count, source ("bundled" or the store's path). */
static int c_roots(lua_State *L) {
    pthread_once(&roots_once, load_roots);
    lua_pushinteger(L, roots_count);
    lua_pushstring(L, roots_source);
    return 2;
}

/* --- configurations ------------------------------------------------------------ */

/* A certificate chain and its key; `name` is the SNI name it serves
 * (exact, or "*." and a suffix), NULL for the default; `alpn`, when set,
 * the only protocol it is served for (ACME's acme-tls/1, RFC 8737). */
typedef struct {
    mbedtls_x509_crt chain;
    mbedtls_pk_context key;
    char *name;
    char *alpn;
} Identity;

typedef struct {
    int refs; /* the userdata and each connection made from it */
    int server;
    int insecure;
    mbedtls_ssl_config conf;
    mbedtls_x509_crt ca; /* the roots given (client), the client CA (server) */
    int has_ca;
    Identity *ids;
    int n_ids;
    char **alpn; /* NULL-terminated */
    mbedtls_ssl_ticket_context ticket;
    int has_ticket;
} Config;

typedef struct {
    Config *config;
} ConfigBox;

static void config_release(Config *config) {
    if (!config || --config->refs > 0)
        return;
    mbedtls_ssl_config_free(&config->conf);
    if (config->has_ca)
        mbedtls_x509_crt_free(&config->ca);
    for (int i = 0; i < config->n_ids; ++i) {
        mbedtls_x509_crt_free(&config->ids[i].chain);
        mbedtls_pk_free(&config->ids[i].key);
        free(config->ids[i].name);
        free(config->ids[i].alpn);
    }
    free(config->ids);
    if (config->alpn) {
        for (char **p = config->alpn; *p; ++p)
            free(*p);
        free(config->alpn);
    }
    if (config->has_ticket)
        mbedtls_ssl_ticket_free(&config->ticket);
    free(config);
}

static int config_gc(lua_State *L) {
    ConfigBox *box = luaL_checkudata(L, 1, CONFIG_META);
    config_release(box->config);
    box->config = NULL;
    return 0;
}

/* Mbed TLS's message for an error code (never key material). */
static void error_text(int code, char *text, size_t size) {
    mbedtls_strerror(code, text, size);
}

/* PEM must be NUL-terminated and its length counts the NUL; DER is taken as
 * is. Lua strings always end with a NUL. */
static size_t parse_length(const char *data, size_t length) {
    return strstr(data, "-----BEGIN") ? length + 1 : length;
}

static int fail_config(lua_State *L, Config *config, const char *fmt, ...) {
    config_release(config);
    va_list args;
    lua_pushnil(L);
    lua_pushliteral(L, "tls: ");
    va_start(args, fmt);
    lua_pushvfstring(L, fmt, args);
    va_end(args);
    lua_concat(L, 2);
    lua_pushliteral(L, "invalid");
    return 3;
}

/* id-pe-acmeIdentifier (RFC 8737): 1.3.6.1.5.5.7.1.31 */
static const char ACME_OID[] = "\x2B\x06\x01\x05\x05\x07\x01\x1F";

/* The one critical extension Mbed TLS does not know that a certificate
 * here may carry: ACME's TLS-ALPN-01 identifier (a server's own). */
/* `p`, when given, receives the extension's 32-byte digest (an OCTET
 * STRING inside the extension's value). */
static int known_extension(void *p, mbedtls_x509_crt const *crt, mbedtls_x509_buf const *oid, int critical,
                           const unsigned char *start, const unsigned char *end) {
    (void)crt, (void)critical;
    if (oid->len != sizeof ACME_OID - 1 || memcmp(oid->p, ACME_OID, oid->len) != 0)
        return -1;
    if (p && end - start == 34 && start[0] == 0x04 && start[1] == 0x20)
        memcpy(p, start + 2, 32);
    return 0;
}

/* mbedtls_x509_crt_parse, with known_extension: every certificate of PEM
 * text, or one DER. 0, the number that failed, or an error. */
static int crt_parse_with(mbedtls_x509_crt *crt, const unsigned char *data, size_t length, void *acme) {
    if (length == 0 || data[length - 1] != 0 || !strstr((const char *)data, "-----BEGIN CERTIFICATE-----"))
        return mbedtls_x509_crt_parse_der_with_ext_cb(crt, data, length, 1, known_extension, acme);
    int parsed = 0, failed = 0, first_error = 0;
    while (length > 1) {
        mbedtls_pem_context pem;
        size_t used;
        mbedtls_pem_init(&pem);
        int r = mbedtls_pem_read_buffer(&pem, "-----BEGIN CERTIFICATE-----", "-----END CERTIFICATE-----", data, NULL,
                                        0, &used);
        if (r == MBEDTLS_ERR_PEM_NO_HEADER_FOOTER_PRESENT) {
            mbedtls_pem_free(&pem);
            break;
        }
        if (r == MBEDTLS_ERR_PEM_BAD_INPUT_DATA) {
            mbedtls_pem_free(&pem);
            return r;
        }
        data += used;
        length -= used;
        if (r == 0) {
            size_t der_length;
            const unsigned char *der = mbedtls_pem_get_buffer(&pem, &der_length);
            r = mbedtls_x509_crt_parse_der_with_ext_cb(crt, der, der_length, 1, known_extension, acme);
            acme = NULL; /* (the first certificate's only) */
        }
        mbedtls_pem_free(&pem);
        if (r == MBEDTLS_ERR_X509_ALLOC_FAILED)
            return r;
        if (r != 0) {
            if (!first_error)
                first_error = r;
            ++failed;
        } else {
            ++parsed;
        }
    }
    return parsed ? failed : first_error ? first_error : MBEDTLS_ERR_X509_INVALID_FORMAT;
}

static int crt_parse(mbedtls_x509_crt *crt, const unsigned char *data, size_t length) {
    return crt_parse_with(crt, data, length, NULL);
}

/* Certificates from field `name` of the table at `index`: a list of PEM or
 * DER strings, every one of which must parse. */
static int parse_certs(lua_State *L, int index, const char *name, mbedtls_x509_crt *crt, char *why, size_t size) {
    lua_getfield(L, index, name);
    int n = (int)lua_objlen(L, -1);
    for (int i = 1; i <= n; ++i) {
        lua_rawgeti(L, -1, i);
        size_t length;
        const char *data = lua_tolstring(L, -1, &length);
        int r = data ? crt_parse(crt, (const unsigned char *)data, parse_length(data, length)) : -1;
        lua_pop(L, 1);
        if (r != 0) {
            if (r > 0)
                snprintf(why, size, "%d certificate(s) could not be parsed", r);
            else
                error_text(r, why, size);
            lua_pop(L, 1);
            return 0;
        }
    }
    lua_pop(L, 1);
    return n;
}

static int string_field(lua_State *L, int index, const char *name, const char **value, size_t *length) {
    lua_getfield(L, index, name);
    *value = lua_tolstring(L, -1, length);
    lua_pop(L, 1); /* the string stays alive: the table holds it */
    return *value != NULL;
}

static int key_matches(mbedtls_pk_context *public, mbedtls_pk_context *private) {
    static const unsigned char digest[32] = "luna: does the key match? ......";
    unsigned char signature[MBEDTLS_PK_SIGNATURE_MAX_SIZE];
    size_t length = 0;
    return mbedtls_pk_sign(private, MBEDTLS_MD_SHA256, digest, sizeof digest, signature, sizeof signature,
                           &length) == 0 &&
           mbedtls_pk_verify(public, MBEDTLS_MD_SHA256, digest, sizeof digest, signature, length) == 0;
}

/* A copy of string field `field` of the table at `index` into *out (left
 * NULL when absent); 0 when out of memory. */
static int copy_field(lua_State *L, int index, const char *field, char **out) {
    const char *value;
    size_t length;
    *out = NULL;
    if (!string_field(L, index, field, &value, &length))
        return 1;
    *out = malloc(length + 1);
    if (!*out)
        return 0;
    memcpy(*out, value, length + 1);
    return 1;
}

/* An identity from the table at `index`: {chain = {pem...}, key = pem,
 * password = ?, name = ?, alpn = ?}. */
static int parse_identity(lua_State *L, int index, Identity *id, char *why, size_t size) {
    mbedtls_x509_crt_init(&id->chain);
    mbedtls_pk_init(&id->key);
    id->name = NULL;
    id->alpn = NULL;
    if (parse_certs(L, index, "chain", &id->chain, why, size) == 0) {
        if (!*why)
            snprintf(why, size, "no certificate");
        return 0;
    }
    const char *key, *password = NULL;
    size_t key_length, password_length = 0;
    if (!string_field(L, index, "key", &key, &key_length)) {
        snprintf(why, size, "no key");
        return 0;
    }
    string_field(L, index, "password", &password, &password_length);
    int r = mbedtls_pk_parse_key(&id->key, (const unsigned char *)key, parse_length(key, key_length),
                                 (const unsigned char *)password, password_length);
    if (r != 0) {
        if (r == MBEDTLS_ERR_PK_PASSWORD_REQUIRED)
            snprintf(why, size, "the key needs a password");
        else if (r == MBEDTLS_ERR_PK_PASSWORD_MISMATCH)
            snprintf(why, size, "wrong password for the key");
        else
            error_text(r, why, size);
        return 0;
    }
    /* The key must be the certificate's: a mismatch would fail every
     * handshake with an obscure alert. A signature by the key that the
     * certificate's public key verifies (mbedtls_pk_check_pair cannot
     * compare RSA keys: TF-PSA-Crypto keeps no public part of a private
     * RSA key). */
    if (!key_matches(&id->chain.pk, &id->key)) {
        snprintf(why, size, "the key does not match the certificate");
        return 0;
    }
    if (!copy_field(L, index, "name", &id->name) || !copy_field(L, index, "alpn", &id->alpn)) {
        snprintf(why, size, "out of memory");
        return 0;
    }
    return 1;
}

/* An SNI name against an identity's name: equal ignoring case, or "*.rest"
 * and a name whose first label is followed by exactly ".rest". */
static int name_matches(const char *pattern, const char *name) {
    if (strcasecmp(pattern, name) == 0)
        return 1;
    if (pattern[0] != '*' || pattern[1] != '.')
        return 0;
    const char *dot = strchr(name, '.');
    return dot && dot != name && strcasecmp(dot, pattern + 1) == 0;
}

/* A host name a client may send as SNI: labels of letters, digits, "-" and
 * "_" of 1 to 63 bytes, at most 253 in all. Anything else (control
 * characters, "/", "..") never reaches conn:hostname(): the handshake fails. */
static int valid_host(const unsigned char *name, size_t length) {
    if (length == 0 || length > 253)
        return 0;
    size_t label = 0;
    for (size_t i = 0; i < length; ++i) {
        unsigned char c = name[i];
        if (c == '.') {
            if (label == 0)
                return 0;
            label = 0;
        } else if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' ||
                   c == '_') {
            if (++label > 63)
                return 0;
        } else {
            return 0;
        }
    }
    return label > 0;
}

typedef struct Conn Conn;
static int sni_callback(void *p, mbedtls_ssl_context *ssl, const unsigned char *name, size_t length);
static int cert_callback(mbedtls_ssl_context *ssl);
static int verify_callback(void *p, mbedtls_x509_crt *crt, int depth, uint32_t *flags);

/* core.config(opts) -> config | nil, message, "invalid". opts: server,
 * min, max ("1.2" | "1.3"), ca (list of PEM/DER; nil: the system's roots for
 * a client), insecure, identities ({chain, key, password, name}...: the
 * default has no name), client_auth (nil | "required" | "optional"), alpn
 * (list), tickets. tls.lua has checked the types. */
static int c_config(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    Config *config = calloc(1, sizeof *config);
    if (!config)
        return luaL_error(L, "tls: out of memory");
    config->refs = 1;
    mbedtls_ssl_config_init(&config->conf);
    mbedtls_x509_crt_init(&config->ca);
    config->has_ca = 1;
    char why[256] = "";

    lua_getfield(L, 1, "server");
    config->server = lua_toboolean(L, -1);
    lua_getfield(L, 1, "insecure");
    config->insecure = lua_toboolean(L, -1);
    lua_pop(L, 2);

    int r = mbedtls_ssl_config_defaults(&config->conf, config->server ? MBEDTLS_SSL_IS_SERVER : MBEDTLS_SSL_IS_CLIENT,
                                        MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT);
    if (r != 0) {
        error_text(r, why, sizeof why);
        return fail_config(L, config, "%s", why);
    }
    mbedtls_ssl_conf_ciphersuites(&config->conf, ciphersuites);
    mbedtls_ssl_conf_groups(&config->conf, groups);
    mbedtls_ssl_conf_tls13_key_exchange_modes(&config->conf, MBEDTLS_SSL_TLS1_3_KEY_EXCHANGE_MODE_EPHEMERAL |
                                                                 MBEDTLS_SSL_TLS1_3_KEY_EXCHANGE_MODE_PSK_EPHEMERAL);
    mbedtls_ssl_conf_extended_master_secret(&config->conf, MBEDTLS_SSL_EXTENDED_MS_ENABLED);

    lua_getfield(L, 1, "min");
    lua_getfield(L, 1, "max");
    int min13 = lua_isstring(L, -2) && strcmp(lua_tostring(L, -2), "1.3") == 0;
    int max12 = lua_isstring(L, -1) && strcmp(lua_tostring(L, -1), "1.2") == 0;
    lua_pop(L, 2);
    mbedtls_ssl_conf_min_tls_version(&config->conf, min13 ? MBEDTLS_SSL_VERSION_TLS1_3 : MBEDTLS_SSL_VERSION_TLS1_2);
    mbedtls_ssl_conf_max_tls_version(&config->conf, max12 ? MBEDTLS_SSL_VERSION_TLS1_2 : MBEDTLS_SSL_VERSION_TLS1_3);

    /* Trust: the roots given, else (a client) the system's. */
    lua_getfield(L, 1, "ca");
    int has_ca_list = !lua_isnil(L, -1);
    lua_pop(L, 1);
    if (has_ca_list && parse_certs(L, 1, "ca", &config->ca, why, sizeof why) == 0)
        return fail_config(L, config, "ca: %s", *why ? why : "no certificate");

    lua_getfield(L, 1, "client_auth");
    const char *client_auth = lua_tostring(L, -1);
    lua_pop(L, 1);
    if (config->server) {
        if (client_auth) {
            if (!has_ca_list)
                return fail_config(L, config, "client_auth needs a ca");
            mbedtls_ssl_conf_ca_chain(&config->conf, &config->ca, NULL);
            mbedtls_ssl_conf_authmode(&config->conf, strcmp(client_auth, "required") == 0
                                                         ? MBEDTLS_SSL_VERIFY_REQUIRED
                                                         : MBEDTLS_SSL_VERIFY_OPTIONAL);
        } else {
            mbedtls_ssl_conf_authmode(&config->conf, MBEDTLS_SSL_VERIFY_NONE);
        }
    } else if (config->insecure) {
        mbedtls_ssl_conf_authmode(&config->conf, MBEDTLS_SSL_VERIFY_NONE);
    } else {
        if (has_ca_list) {
            mbedtls_ssl_conf_ca_chain(&config->conf, &config->ca, NULL);
        } else {
            pthread_once(&roots_once, load_roots);
            if (roots_count == 0)
                return fail_config(L, config, "no root certificates could be loaded");
            mbedtls_ssl_conf_ca_chain(&config->conf, &roots, NULL);
        }
        mbedtls_ssl_conf_authmode(&config->conf, MBEDTLS_SSL_VERIFY_REQUIRED);
    }

    /* Certificates: a client's own (mTLS), a server's by name. */
    lua_getfield(L, 1, "identities");
    int n = lua_istable(L, -1) ? (int)lua_objlen(L, -1) : 0;
    if (n > 0) {
        config->ids = calloc((size_t)n, sizeof *config->ids);
        if (!config->ids) {
            lua_pop(L, 1);
            return fail_config(L, config, "out of memory");
        }
    }
    for (int i = 1; i <= n; ++i) {
        lua_rawgeti(L, -1, i);
        Identity *id = &config->ids[config->n_ids];
        int ok = parse_identity(L, lua_gettop(L), id, why, sizeof why);
        ++config->n_ids; /* freed with the configuration, even half-made */
        lua_pop(L, 1);
        if (!ok) {
            lua_pop(L, 1);
            return fail_config(L, config, "certificate %d: %s", i, why);
        }
        if (!id->name && !id->alpn) {
            r = mbedtls_ssl_conf_own_cert(&config->conf, &id->chain, &id->key);
            if (r != 0) {
                error_text(r, why, sizeof why);
                lua_pop(L, 1);
                return fail_config(L, config, "certificate %d: %s", i, why);
            }
        }
    }
    lua_pop(L, 1);
    if (config->server) {
        if (config->n_ids == 0)
            return fail_config(L, config, "a server needs a certificate");
        mbedtls_ssl_conf_sni(&config->conf, sni_callback, config);
        mbedtls_ssl_conf_cert_cb(&config->conf, cert_callback);
    }

    /* ALPN: the protocols, in order of preference. */
    lua_getfield(L, 1, "alpn");
    n = lua_istable(L, -1) ? (int)lua_objlen(L, -1) : 0;
    if (n > 0) {
        config->alpn = calloc((size_t)n + 1, sizeof *config->alpn);
        if (!config->alpn) {
            lua_pop(L, 1);
            return fail_config(L, config, "out of memory");
        }
        for (int i = 1; i <= n; ++i) {
            lua_rawgeti(L, -1, i);
            size_t length;
            const char *protocol = lua_tolstring(L, -1, &length);
            config->alpn[i - 1] = protocol ? malloc(length + 1) : NULL;
            if (config->alpn[i - 1])
                memcpy(config->alpn[i - 1], protocol, length + 1);
            lua_pop(L, 1);
            if (!config->alpn[i - 1]) {
                lua_pop(L, 1);
                return fail_config(L, config, "out of memory");
            }
        }
        r = mbedtls_ssl_conf_alpn_protocols(&config->conf, (const char *const *)config->alpn);
        if (r != 0) {
            lua_pop(L, 1);
            error_text(r, why, sizeof why);
            return fail_config(L, config, "alpn: %s", why);
        }
    }
    lua_pop(L, 1);

    /* Session tickets: a server encrypts them with AES-256-GCM keys that
     * Mbed TLS rotates every hour (a ticket lives at most that long). */
    lua_getfield(L, 1, "tickets");
    int tickets = lua_toboolean(L, -1);
    lua_pop(L, 1);
    if (config->server) {
        if (tickets) {
            mbedtls_ssl_ticket_init(&config->ticket);
            config->has_ticket = 1;
            r = mbedtls_ssl_ticket_setup(&config->ticket, PSA_ALG_GCM, PSA_KEY_TYPE_AES, 256, 3600);
            if (r != 0) {
                error_text(r, why, sizeof why);
                return fail_config(L, config, "tickets: %s", why);
            }
            mbedtls_ssl_conf_session_tickets_cb(&config->conf, mbedtls_ssl_ticket_write, mbedtls_ssl_ticket_parse,
                                                &config->ticket);
        } else {
            mbedtls_ssl_conf_new_session_tickets(&config->conf, 0);
        }
    } else {
        mbedtls_ssl_conf_session_tickets(&config->conf, MBEDTLS_SSL_SESSION_TICKETS_ENABLED);
    }

    ConfigBox *box = lua_newuserdata(L, sizeof *box);
    box->config = config;
    luaL_getmetatable(L, CONFIG_META);
    lua_setmetatable(L, -2);
    return 1;
}

/* --- connections ------------------------------------------------------------------ */

struct Conn {
    mbedtls_ssl_context ssl;
    Config *config;
    int fd;
    int ready;              /* the context is set up (and must be freed) */
    int err;                /* errno of the last failed recv/send */
    int failed;             /* a fatal error: nothing more but close */
    int peer_closed;        /* close_notify arrived: every read is the end */
    const void *pending;    /* a write Mbed TLS has not finished: its data, */
    size_t pending_length;  /*   length (the next call must repeat them) */
    int pending_ref;        /*   and the string held, so its address stays its own */
    unsigned char ip[16];   /* a client's peer given as an address */
    size_t ip_length;
    char host[256];         /* a client's peer given as a name */
    char sni[256];          /* a server's: the name the client asked for */
    unsigned char *session; /* the last session to resume, saved */
    size_t session_length;
    char *keylog; /* SSLKEYLOGFILE at the handshake, or NULL */
};

static Conn *check_conn(lua_State *L) {
    Conn *conn = luaL_checkudata(L, 1, CONN_META);
    if (!conn->ready)
        luaL_error(L, "tls: the connection is closed");
    return conn;
}

static void conn_free(lua_State *L, Conn *conn) {
    luaL_unref(L, LUA_REGISTRYINDEX, conn->pending_ref);
    conn->pending_ref = LUA_NOREF;
    if (conn->ready) {
        mbedtls_ssl_free(&conn->ssl);
        conn->ready = 0;
    }
    if (conn->session) {
        mbedtls_platform_zeroize(conn->session, conn->session_length);
        free(conn->session);
        conn->session = NULL;
    }
    free(conn->keylog);
    conn->keylog = NULL;
    config_release(conn->config);
    conn->config = NULL;
}

static int conn_gc(lua_State *L) {
    conn_free(L, luaL_checkudata(L, 1, CONN_META));
    return 0;
}

/* conn:free(): releases the context now (the descriptor is net's). */
static int conn_close(lua_State *L) {
    conn_free(L, luaL_checkudata(L, 1, CONN_META));
    return 0;
}

/* The errno of the socket call that just failed. Winsock does not set errno: its error is WSAGetLastError()'s, and
 * reading a stale errno there made a reset look like "would block" (a handshake that never ended) or a refusal. */
static int socket_errno(void) {
#ifdef _WIN32
    switch (WSAGetLastError()) {
    case WSAEWOULDBLOCK: return EWOULDBLOCK;
    case WSAEINTR: return EINTR;
    case WSAECONNRESET: return ECONNRESET;
    case WSAECONNABORTED: return ECONNABORTED;
    case WSAETIMEDOUT: return ETIMEDOUT;
    case WSAENOTCONN: return ENOTCONN;
    case WSAESHUTDOWN: return EPIPE;
    case WSAECONNREFUSED: return ECONNREFUSED;
    case WSAENETRESET: return ENETRESET;
    case WSAEHOSTUNREACH: return EHOSTUNREACH;
    case WSAENETUNREACH: return ENETUNREACH;
    case WSAEACCES: return EACCES;
    case WSAENOTSOCK: return ENOTSOCK;
    default: return EIO;
    }
#else
    return errno;
#endif
}

static int bio_send(void *p, const unsigned char *buffer, size_t length) {
    Conn *conn = p;
    ssize_t r;
    int err;
    while ((r = send(conn->fd, (const void *)buffer, length, MSG_NOSIGNAL)) < 0 && (err = socket_errno()) == EINTR) {
    }
    if (r >= 0)
        return (int)r;
    err = socket_errno();
    if (err == EAGAIN || err == EWOULDBLOCK)
        return MBEDTLS_ERR_SSL_WANT_WRITE;
    conn->err = err;
    return MBEDTLS_ERR_NET_SEND_FAILED;
}

static int bio_recv(void *p, unsigned char *buffer, size_t length) {
    Conn *conn = p;
    ssize_t r;
    int err;
    while ((r = recv(conn->fd, (void *)buffer, length, 0)) < 0 && (err = socket_errno()) == EINTR) {
    }
    if (r >= 0)
        return (int)r; /* 0: the peer closed the socket */
    err = socket_errno();
    if (err == EAGAIN || err == EWOULDBLOCK)
        return MBEDTLS_ERR_SSL_WANT_READ;
    conn->err = err;
    return MBEDTLS_ERR_NET_RECV_FAILED;
}

/* SSLKEYLOGFILE, NSS's format (for Wireshark): one line per secret, written
 * with one append so threads cannot mix lines. Only when the variable was
 * set at the handshake. */
static void export_keys(void *p, mbedtls_ssl_key_export_type type, const unsigned char *secret, size_t secret_length,
                        const unsigned char client_random[32], const unsigned char server_random[32],
                        mbedtls_tls_prf_types prf) {
    (void)server_random;
    (void)prf;
    Conn *conn = p;
    if (!conn->keylog)
        return;
    const char *label;
    switch (type) {
    case MBEDTLS_SSL_KEY_EXPORT_TLS12_MASTER_SECRET:
        label = "CLIENT_RANDOM";
        break;
    case MBEDTLS_SSL_KEY_EXPORT_TLS1_3_CLIENT_HANDSHAKE_TRAFFIC_SECRET:
        label = "CLIENT_HANDSHAKE_TRAFFIC_SECRET";
        break;
    case MBEDTLS_SSL_KEY_EXPORT_TLS1_3_SERVER_HANDSHAKE_TRAFFIC_SECRET:
        label = "SERVER_HANDSHAKE_TRAFFIC_SECRET";
        break;
    case MBEDTLS_SSL_KEY_EXPORT_TLS1_3_CLIENT_APPLICATION_TRAFFIC_SECRET:
        label = "CLIENT_TRAFFIC_SECRET_0";
        break;
    case MBEDTLS_SSL_KEY_EXPORT_TLS1_3_SERVER_APPLICATION_TRAFFIC_SECRET:
        label = "SERVER_TRAFFIC_SECRET_0";
        break;
    case MBEDTLS_SSL_KEY_EXPORT_TLS1_3_CLIENT_EARLY_SECRET:
        label = "CLIENT_EARLY_TRAFFIC_SECRET";
        break;
    case MBEDTLS_SSL_KEY_EXPORT_TLS1_3_EARLY_EXPORTER_SECRET:
        label = "EARLY_EXPORTER_SECRET";
        break;
    default:
        return;
    }
    if (secret_length > 64)
        return;
    char line[64 + 1 + 64 + 1 + 128 + 2];
    static const char hex[] = "0123456789abcdef";
    size_t at = (size_t)snprintf(line, sizeof line, "%s ", label);
    for (int i = 0; i < 32; ++i) {
        line[at++] = hex[client_random[i] >> 4];
        line[at++] = hex[client_random[i] & 15];
    }
    line[at++] = ' ';
    for (size_t i = 0; i < secret_length; ++i) {
        line[at++] = hex[secret[i] >> 4];
        line[at++] = hex[secret[i] & 15];
    }
    line[at++] = '\n';
    int fd = open(conn->keylog, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    if (fd >= 0) {
        ssize_t r;
        while ((r = write(fd, line, at)) < 0 && errno == EINTR) {
        }
        (void)r;
        close(fd);
    }
    mbedtls_platform_zeroize(line, sizeof line);
}

/* A server's SNI: a valid name, kept for conn:hostname() and for
 * cert_callback, which chooses once the protocol is known too. A name no
 * certificate serves, without a default, is refused here (the client gets
 * an unrecognized_name alert). */
static int sni_callback(void *p, mbedtls_ssl_context *ssl, const unsigned char *name, size_t length) {
    Config *config = p;
    Conn *conn = mbedtls_ssl_get_user_data_p(ssl);
    if (!valid_host(name, length))
        return -1;
    memcpy(conn->sni, name, length);
    conn->sni[length] = 0;
    for (int i = 0; i < config->n_ids; ++i) {
        const char *pattern = config->ids[i].name;
        if (!pattern ? !config->ids[i].alpn
                     : config->ids[i].alpn ? strcasecmp(pattern, conn->sni) == 0 : name_matches(pattern, conn->sni))
            return 0;
    }
    return -1;
}

/* A server's certificate, after the ClientHello (ALPN chosen): when the
 * protocol has identities of its own (acme-tls/1), only one of those for
 * the exact name, or the handshake fails; else the identity for the name
 * (exact, then a wildcard), else the default, else the handshake fails. */
static int cert_callback(mbedtls_ssl_context *ssl) {
    Conn *conn = mbedtls_ssl_get_user_data_p(ssl);
    Config *config = conn->config;
    const char *alpn = mbedtls_ssl_get_alpn_protocol(ssl);
    if (alpn) {
        int own = 0;
        for (int i = 0; i < config->n_ids; ++i) {
            Identity *id = &config->ids[i];
            if (!id->alpn || strcmp(id->alpn, alpn) != 0)
                continue;
            own = 1;
            if (conn->sni[0] && strcasecmp(id->name, conn->sni) == 0)
                return mbedtls_ssl_set_hs_own_cert(ssl, &id->chain, &id->key);
        }
        if (own)
            return -1;
    }
    if (conn->sni[0]) {
        for (int pass = 0; pass < 2; ++pass) {
            for (int i = 0; i < config->n_ids; ++i) {
                Identity *id = &config->ids[i];
                if (!id->name || id->alpn || (id->name[0] == '*') != pass || !name_matches(id->name, conn->sni))
                    continue;
                return mbedtls_ssl_set_hs_own_cert(ssl, &id->chain, &id->key);
            }
        }
    }
    for (int i = 0; i < config->n_ids; ++i)
        if (!config->ids[i].name && !config->ids[i].alpn)
            return 0;
    return -1;
}

/* A dNSName entry against the host: equal ignoring case, or "*." and a
 * host whose first label (not empty) is followed by exactly the rest. */
static int dns_matches(const unsigned char *entry, size_t length, const char *host) {
    size_t host_length = strlen(host);
    if (length == host_length && strncasecmp((const char *)entry, host, length) == 0)
        return 1;
    if (length < 3 || entry[0] != '*' || entry[1] != '.')
        return 0;
    const char *dot = strchr(host, '.');
    return dot && dot != host && (size_t)(host + host_length - dot) == length - 1 &&
           strncasecmp(dot, (const char *)entry + 1, length - 1) == 0;
}

/* A client's check of the peer's own certificate (depth 0), besides Mbed
 * TLS's: the name must be one of its subject alternative names of the right
 * kind: a dNSName for a host name (never the subject's CN, which Mbed TLS
 * falls back to, nor a URI it also accepts), an iPAddress for an address
 * (never sent as SNI). */
static int verify_callback(void *p, mbedtls_x509_crt *crt, int depth, uint32_t *flags) {
    Conn *conn = p;
    if (depth != 0)
        return 0;
    if (mbedtls_x509_crt_has_ext_type(crt, MBEDTLS_X509_EXT_SUBJECT_ALT_NAME)) {
        for (const mbedtls_x509_sequence *san = &crt->subject_alt_names; san; san = san->next) {
            int tag = san->buf.tag & MBEDTLS_ASN1_TAG_VALUE_MASK;
            if (conn->ip_length ? tag == MBEDTLS_X509_SAN_IP_ADDRESS && san->buf.len == conn->ip_length &&
                                      memcmp(san->buf.p, conn->ip, conn->ip_length) == 0
                                : tag == MBEDTLS_X509_SAN_DNS_NAME && dns_matches(san->buf.p, san->buf.len, conn->host))
                return 0;
        }
    }
    *flags |= MBEDTLS_X509_BADCERT_CN_MISMATCH;
    return 0;
}

/* config:conn(fd, hostname, ip, session) -> conn | nil, message, code. A
 * client verifies `hostname` (sent as SNI) or `ip` (the raw address), and
 * may resume `session` (conn:session()'s bytes). */
static int config_conn(lua_State *L) {
    ConfigBox *box = luaL_checkudata(L, 1, CONFIG_META);
    int fd = luaL_checkint(L, 2);
    const char *hostname = luaL_optstring(L, 3, NULL);
    size_t ip_length = 0, session_length = 0;
    const char *ip = luaL_optlstring(L, 4, NULL, &ip_length);
    const char *session = luaL_optlstring(L, 5, NULL, &session_length);
    if (!box->config)
        return luaL_error(L, "tls: the configuration is closed");
    if (ip && ip_length != 4 && ip_length != 16)
        return luaL_argerror(L, 4, "a raw address of 4 or 16 bytes expected");

    Conn *conn = lua_newuserdata(L, sizeof *conn);
    memset(conn, 0, sizeof *conn);
    conn->fd = fd;
    conn->pending_ref = LUA_NOREF;
    luaL_getmetatable(L, CONN_META);
    lua_setmetatable(L, -2);
    conn->config = box->config;
    ++box->config->refs;
    mbedtls_ssl_init(&conn->ssl);
    conn->ready = 1;

    char why[160];
    int r = mbedtls_ssl_setup(&conn->ssl, &box->config->conf);
    if (r == 0 && !box->config->server) {
        if (ip) {
            memcpy(conn->ip, ip, ip_length);
            conn->ip_length = ip_length;
            r = mbedtls_ssl_set_hostname(&conn->ssl, NULL);
        } else {
            r = mbedtls_ssl_set_hostname(&conn->ssl, hostname);
            if (hostname && strlen(hostname) < sizeof conn->host)
                memcpy(conn->host, hostname, strlen(hostname) + 1);
        }
        if (!box->config->insecure)
            mbedtls_ssl_set_verify(&conn->ssl, verify_callback, conn);
    }
    if (r == 0 && session && !box->config->server) {
        mbedtls_ssl_session saved;
        mbedtls_ssl_session_init(&saved);
        /* A session that does not load (another version of luna, damaged)
         * only means a full handshake. */
        if (mbedtls_ssl_session_load(&saved, (const unsigned char *)session, session_length) == 0)
            mbedtls_ssl_set_session(&conn->ssl, &saved);
        mbedtls_ssl_session_free(&saved);
    }
    if (r != 0) {
        conn_free(L, conn);
        error_text(r, why, sizeof why);
        return luna_std_fail(L, "tls", "invalid", "%s", why);
    }
    mbedtls_ssl_set_user_data_p(&conn->ssl, conn);
    mbedtls_ssl_set_bio(&conn->ssl, conn, bio_send, bio_recv, NULL);
    const char *keylog = getenv("SSLKEYLOGFILE");
    if (keylog && *keylog) {
        conn->keylog = strdup(keylog);
        mbedtls_ssl_set_export_keys_cb(&conn->ssl, export_keys, conn);
    }
    return 1;
}

/* The reasons of a failed verification. */
static void verify_reasons(uint32_t flags, char *text, size_t size) {
    static const struct {
        uint32_t flag;
        const char *reason;
    } reasons[] = {
        {MBEDTLS_X509_BADCERT_MISSING, "no certificate"},
        {MBEDTLS_X509_BADCERT_EXPIRED, "expired"},
        {MBEDTLS_X509_BADCERT_FUTURE, "not yet valid"},
        {MBEDTLS_X509_BADCERT_NOT_TRUSTED, "untrusted"},
        {MBEDTLS_X509_BADCERT_CN_MISMATCH, "name mismatch"},
        {MBEDTLS_X509_BADCERT_KEY_USAGE, "key usage"},
        {MBEDTLS_X509_BADCERT_EXT_KEY_USAGE, "key usage"},
        {MBEDTLS_X509_BADCERT_NS_CERT_TYPE, "key usage"},
        {MBEDTLS_X509_BADCERT_BAD_MD, "weak signature"},
        {MBEDTLS_X509_BADCERT_BAD_PK, "weak signature"},
        {MBEDTLS_X509_BADCERT_BAD_KEY, "weak key"},
        {MBEDTLS_X509_BADCERT_OTHER, "rejected"},
    };
    size_t at = 0;
    text[0] = 0;
    for (size_t i = 0; i < sizeof reasons / sizeof *reasons; ++i) {
        if (!(flags & reasons[i].flag) || strstr(text, reasons[i].reason))
            continue;
        at += (size_t)snprintf(text + at, size - at, "%s%s", at ? ", " : "", reasons[i].reason);
        if (at >= size)
            break;
    }
    if (!text[0])
        snprintf(text, size, "rejected");
}

/* nil, message, code for Mbed TLS's error `r` in `func`. The connection is
 * then unusable (Mbed TLS: "you must stop using the context"). */
static int push_error(lua_State *L, Conn *conn, const char *func, int r) {
    char text[200];
    conn->failed = 1;
    if (r == MBEDTLS_ERR_NET_SEND_FAILED || r == MBEDTLS_ERR_NET_RECV_FAILED)
        return luna_std_fail_errno(L, func, "the connection", conn->err);
    if (r == MBEDTLS_ERR_SSL_CONN_EOF)
        return luna_std_fail(L, func, "closed",
                             mbedtls_ssl_is_handshake_over(&conn->ssl)
                                 ? "the peer closed the connection without close_notify (the data may be cut short)"
                                 : "the peer closed the connection during the handshake");
    if (r == MBEDTLS_ERR_X509_CERT_VERIFY_FAILED || r == MBEDTLS_ERR_SSL_NO_CLIENT_CERTIFICATE) {
        uint32_t flags = mbedtls_ssl_get_verify_result(&conn->ssl);
        if (r == MBEDTLS_ERR_SSL_NO_CLIENT_CERTIFICATE)
            flags |= MBEDTLS_X509_BADCERT_MISSING;
        verify_reasons(flags, text, sizeof text);
        return luna_std_fail(L, func, "certificate", "%s certificate refused: %s",
                             conn->config->server ? "the client's" : "the server's", text);
    }
    if (r == MBEDTLS_ERR_SSL_FATAL_ALERT_MESSAGE)
        return luna_std_fail(L, func, "tls", "the peer ended the handshake (alert %d)",
                             mbedtls_ssl_get_fatal_alert(&conn->ssl));
    error_text(r, text, sizeof text);
    return luna_std_fail(L, func, "tls", "%s", text);
}

static int push_wait(lua_State *L, int r) {
    lua_pushboolean(L, 0);
    lua_pushstring(L, r == MBEDTLS_ERR_SSL_WANT_WRITE ? "w" : "r");
    return 2;
}

/* Only the socket is waited for: nothing asynchronous or restartable is
 * configured, so Mbed TLS's other "in progress" answers are errors. */
static int is_wait(int r) {
    return r == MBEDTLS_ERR_SSL_WANT_READ || r == MBEDTLS_ERR_SSL_WANT_WRITE;
}

static int unusable(lua_State *L, const char *func) {
    return luna_std_fail(L, func, "closed", "the connection failed before and cannot be used");
}

/* Keeps the session to resume: after a TLS 1.2 handshake, and after each
 * ticket of a TLS 1.3 server. */
static void save_session(Conn *conn) {
    if (conn->config->server)
        return;
    mbedtls_ssl_session session;
    mbedtls_ssl_session_init(&session);
    if (mbedtls_ssl_get_session(&conn->ssl, &session) == 0) {
        size_t length = 0;
        mbedtls_ssl_session_save(&session, NULL, 0, &length);
        unsigned char *data = length ? malloc(length) : NULL;
        if (data && mbedtls_ssl_session_save(&session, data, length, &length) == 0) {
            if (conn->session) {
                mbedtls_platform_zeroize(conn->session, conn->session_length);
                free(conn->session);
            }
            conn->session = data;
            conn->session_length = length;
        } else {
            free(data);
        }
    }
    mbedtls_ssl_session_free(&session);
}

/* conn:handshake() -> true | false, "r" | "w" | nil, message, code */
static int conn_handshake(lua_State *L) {
    Conn *conn = check_conn(L);
    if (conn->failed)
        return unusable(L, "tls.handshake");
    int r = mbedtls_ssl_handshake(&conn->ssl);
    if (r == 0) {
        if (mbedtls_ssl_get_version_number(&conn->ssl) == MBEDTLS_SSL_VERSION_TLS1_2)
            save_session(conn);
        lua_pushboolean(L, 1);
        return 1;
    }
    if (is_wait(r))
        return push_wait(L, r);
    return push_error(L, conn, "tls.handshake", r);
}

/* conn:recv(n) -> data | "" (close_notify) | false, "r" | "w" | nil,
 * message, code ("closed" when the socket ends without close_notify) */
static int conn_recv(lua_State *L) {
    Conn *conn = check_conn(L);
    size_t n = (size_t)luaL_checkinteger(L, 2);
    if (conn->peer_closed) {
        lua_pushliteral(L, "");
        return 1;
    }
    if (conn->failed)
        return unusable(L, "read");
    unsigned char buffer[READ_MAX];
    if (n > sizeof buffer)
        n = sizeof buffer;
    for (;;) {
        int r = mbedtls_ssl_read(&conn->ssl, buffer, n);
        if (r > 0) {
            lua_pushlstring(L, (const char *)buffer, (size_t)r);
            mbedtls_platform_zeroize(buffer, (size_t)r);
            return 1;
        }
        if (r == MBEDTLS_ERR_SSL_RECEIVED_NEW_SESSION_TICKET) {
            save_session(conn);
            continue;
        }
        if (r == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) {
            conn->peer_closed = 1;
            lua_pushliteral(L, "");
            return 1;
        }
        if (r == 0) /* the socket ended without close_notify: maybe cut short */
            return push_error(L, conn, "read", MBEDTLS_ERR_SSL_CONN_EOF);
        if (is_wait(r))
            return push_wait(L, r);
        return push_error(L, conn, "read", r);
    }
}

/* conn:send(data, from) -> count | false, "r" | "w" | nil, message, code.
 * After false, Mbed TLS must get the same data again: a different write
 * then (one that timed out and was abandoned) breaks the connection rather
 * than send what the caller believes unsent. The string is held meanwhile,
 * so no other string can take its address. */
static int conn_send(lua_State *L) {
    Conn *conn = check_conn(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    lua_Integer from = luaL_optinteger(L, 3, 1);
    luaL_argcheck(L, from >= 1 && (size_t)(from - 1) <= size, 3, "out of range");
    if (conn->failed)
        return unusable(L, "write");
    const void *at = data + from - 1;
    size_t length = size - (size_t)(from - 1);
    if (conn->pending && (conn->pending != at || conn->pending_length != length)) {
        conn->failed = 1;
        return luna_std_fail(L, "write", "closed", "an earlier write was interrupted: the connection cannot be used");
    }
    int r;
    while ((r = mbedtls_ssl_write(&conn->ssl, at, length)) == MBEDTLS_ERR_SSL_RECEIVED_NEW_SESSION_TICKET)
        save_session(conn);
    if (r >= 0) {
        conn->pending = NULL;
        luaL_unref(L, LUA_REGISTRYINDEX, conn->pending_ref);
        conn->pending_ref = LUA_NOREF;
        lua_pushinteger(L, r);
        return 1;
    }
    if (is_wait(r)) {
        if (!conn->pending) {
            conn->pending = at;
            conn->pending_length = length;
            lua_pushvalue(L, 2);
            conn->pending_ref = luaL_ref(L, LUA_REGISTRYINDEX);
        }
        return push_wait(L, r);
    }
    return push_error(L, conn, "write", r);
}

/* conn:close_notify() -> true | false, "r" | "w" | nil, message, code */
static int conn_close_notify(lua_State *L) {
    Conn *conn = check_conn(L);
    if (conn->failed)
        return unusable(L, "close");
    int r = mbedtls_ssl_close_notify(&conn->ssl);
    if (r == 0) {
        lua_pushboolean(L, 1);
        return 1;
    }
    if (is_wait(r))
        return push_wait(L, r);
    return push_error(L, conn, "close", r);
}

/* conn:info() -> {version, cipher, alpn, hostname} */
static int conn_info(lua_State *L) {
    Conn *conn = check_conn(L);
    lua_createtable(L, 0, 4);
    lua_pushstring(L, mbedtls_ssl_get_version(&conn->ssl));
    lua_setfield(L, -2, "version");
    lua_pushstring(L, mbedtls_ssl_get_ciphersuite(&conn->ssl));
    lua_setfield(L, -2, "cipher");
    const char *alpn = mbedtls_ssl_get_alpn_protocol(&conn->ssl);
    if (alpn) {
        lua_pushstring(L, alpn);
        lua_setfield(L, -2, "alpn");
    }
    if (conn->config->server && conn->sni[0]) {
        lua_pushstring(L, conn->sni);
        lua_setfield(L, -2, "hostname");
    }
    return 1;
}

/* conn:session() -> bytes | nil: secret (it resumes the session). */
static int conn_session(lua_State *L) {
    Conn *conn = check_conn(L);
    if (!conn->session)
        return 0;
    lua_pushlstring(L, (const char *)conn->session, conn->session_length);
    return 1;
}

static void push_time(lua_State *L, const mbedtls_x509_time *t) {
    lua_pushfstring(L, "%d-%s%d-%s%dT%s%d:%s%d:%s%dZ", t->year, t->mon < 10 ? "0" : "", t->mon, t->day < 10 ? "0" : "",
                    t->day, t->hour < 10 ? "0" : "", t->hour, t->min < 10 ? "0" : "", t->min, t->sec < 10 ? "0" : "",
                    t->sec);
}

static void push_sha256(lua_State *L, const unsigned char *data, size_t length) {
    unsigned char digest[32];
    size_t digest_length = 0;
    if (psa_hash_compute(PSA_ALG_SHA_256, data, length, digest, sizeof digest, &digest_length) != PSA_SUCCESS)
        luaL_error(L, "tls: SHA-256 failed");
    lua_pushlstring(L, (const char *)digest, digest_length);
}

/* conn:peer_certificate() -> {subject, issuer, sans, not_before, not_after,
 * sha256 (raw, of the DER), spki_sha256 (raw, of the public key), der,
 * verified (the chain and the name were checked and passed)} | nil */
/* A certificate's fields, pushed as a table. */
static void push_crt_info(lua_State *L, const mbedtls_x509_crt *crt) {
    char text[512];
    lua_createtable(L, 0, 8);
    if (mbedtls_x509_dn_gets(text, sizeof text, &crt->subject) < 0)
        text[0] = 0;
    lua_pushstring(L, text);
    lua_setfield(L, -2, "subject");
    if (mbedtls_x509_dn_gets(text, sizeof text, &crt->issuer) < 0)
        text[0] = 0;
    lua_pushstring(L, text);
    lua_setfield(L, -2, "issuer");
    lua_newtable(L);
    int n = 0;
    if (mbedtls_x509_crt_has_ext_type(crt, MBEDTLS_X509_EXT_SUBJECT_ALT_NAME)) {
        for (const mbedtls_x509_sequence *san = &crt->subject_alt_names; san; san = san->next) {
            int tag = san->buf.tag & MBEDTLS_ASN1_TAG_VALUE_MASK;
            if (tag == MBEDTLS_X509_SAN_DNS_NAME) {
                lua_pushlstring(L, (const char *)san->buf.p, san->buf.len);
            } else if (tag == MBEDTLS_X509_SAN_IP_ADDRESS && (san->buf.len == 4 || san->buf.len == 16)) {
                char address[INET6_ADDRSTRLEN];
                inet_ntop(san->buf.len == 4 ? AF_INET : AF_INET6, san->buf.p, address, sizeof address);
                lua_pushstring(L, address);
            } else {
                continue;
            }
            lua_rawseti(L, -2, ++n);
        }
    }
    lua_setfield(L, -2, "sans");
    push_time(L, &crt->valid_from);
    lua_setfield(L, -2, "not_before");
    push_time(L, &crt->valid_to);
    lua_setfield(L, -2, "not_after");
    push_sha256(L, crt->raw.p, crt->raw.len);
    lua_setfield(L, -2, "sha256");
    push_sha256(L, crt->pk_raw.p, crt->pk_raw.len);
    lua_setfield(L, -2, "spki_sha256");
    lua_pushlstring(L, (const char *)crt->raw.p, crt->raw.len);
    lua_setfield(L, -2, "der");
}

static int conn_peer_certificate(lua_State *L) {
    Conn *conn = check_conn(L);
    const mbedtls_x509_crt *crt = mbedtls_ssl_get_peer_cert(&conn->ssl);
    if (!crt)
        return 0;
    push_crt_info(L, crt);
    lua_pushboolean(L, mbedtls_ssl_get_verify_result(&conn->ssl) == 0);
    lua_setfield(L, -2, "verified");
    return 1;
}

/* --- certificates and signing requests ------------------------------------------ */

static int fail_x509(lua_State *L, const char *func, int code) {
    char why[200];
    error_text(code, why, sizeof why);
    lua_pushnil(L);
    lua_pushfstring(L, "tls.%s: %s", func, why);
    lua_pushliteral(L, "invalid");
    return 3;
}

static int fail_text(lua_State *L, const char *func, const char *text) {
    lua_pushnil(L);
    lua_pushfstring(L, "tls.%s: %s", func, text);
    lua_pushliteral(L, "invalid");
    return 3;
}

/* A private key from field `field` (PEM or DER, unencrypted). */
static int load_key(lua_State *L, int index, const char *field, mbedtls_pk_context *key) {
    const char *data;
    size_t length;
    if (!string_field(L, index, field, &data, &length))
        return MBEDTLS_ERR_PK_BAD_INPUT_DATA;
    return mbedtls_pk_parse_key(key, (const unsigned char *)data, parse_length(data, length), NULL, 0);
}

/* The subject alternative names of field "names" (host names, IPv4 and
 * IPv6 addresses) as Mbed TLS's list, in `nodes` and `ips` (n entries),
 * last first: Mbed TLS writes the list backwards. */
static int san_list(lua_State *L, int index, mbedtls_x509_san_list *nodes, unsigned char (*ips)[16], int n) {
    lua_getfield(L, index, "names");
    for (int i = 0; i < n; ++i) {
        lua_rawgeti(L, -1, i + 1);
        size_t length;
        const char *name = lua_tolstring(L, -1, &length);
        lua_pop(L, 1); /* the table keeps the string */
        mbedtls_x509_san_list *node = &nodes[n - 1 - i];
        memset(node, 0, sizeof *node);
        node->next = i > 0 ? &nodes[n - i] : NULL;
        if (inet_pton(AF_INET, name, ips[i]) == 1) {
            node->node.type = MBEDTLS_X509_SAN_IP_ADDRESS;
            node->node.san.unstructured_name.p = ips[i];
            node->node.san.unstructured_name.len = 4;
        } else if (inet_pton(AF_INET6, name, ips[i]) == 1) {
            node->node.type = MBEDTLS_X509_SAN_IP_ADDRESS;
            node->node.san.unstructured_name.p = ips[i];
            node->node.san.unstructured_name.len = 16;
        } else {
            node->node.type = MBEDTLS_X509_SAN_DNS_NAME;
            node->node.san.unstructured_name.p = (unsigned char *)name;
            node->node.san.unstructured_name.len = length;
        }
    }
    lua_pop(L, 1);
    return n;
}

/* The PEM a writer made into `buffer`, pushed. */
static int push_pem(lua_State *L, unsigned char *buffer) {
    lua_pushstring(L, (const char *)buffer);
    return 1;
}

#define X509_BUFFER 16384

/* core.csr({key, subject, names}) -> pem | nil, message, "invalid".
 * tls.lua has checked the types (names: 1 to 100 strings). */
static int c_csr(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_getfield(L, 1, "names");
    int n = (int)lua_objlen(L, -1);
    lua_pop(L, 1);
    mbedtls_pk_context key;
    mbedtls_x509write_csr csr;
    mbedtls_pk_init(&key);
    mbedtls_x509write_csr_init(&csr);
    mbedtls_x509_san_list *nodes = calloc((size_t)n, sizeof *nodes);
    unsigned char(*ips)[16] = calloc((size_t)n, sizeof *ips);
    unsigned char *buffer = malloc(X509_BUFFER);
    const char *subject = NULL;
    size_t subject_length;
    int r = (!nodes || !ips || !buffer) ? MBEDTLS_ERR_X509_ALLOC_FAILED : load_key(L, 1, "key", &key);
    if (r == 0) {
        string_field(L, 1, "subject", &subject, &subject_length);
        mbedtls_x509write_csr_set_key(&csr, &key);
        mbedtls_x509write_csr_set_md_alg(&csr, MBEDTLS_MD_SHA256);
        r = mbedtls_x509write_csr_set_subject_name(&csr, subject);
    }
    if (r == 0 && n > 0)
        r = mbedtls_x509write_csr_set_subject_alternative_name(&csr, (san_list(L, 1, nodes, ips, n), nodes));
    if (r == 0)
        r = mbedtls_x509write_csr_pem(&csr, buffer, X509_BUFFER);
    int results = r == 0 ? push_pem(L, buffer) : fail_x509(L, "csr", r);
    mbedtls_x509write_csr_free(&csr);
    mbedtls_pk_free(&key);
    free(nodes);
    free(ips);
    free(buffer);
    return results;
}

/* core.certificate({key | csr, subject, names, issuer_cert?, issuer_key?,
 * not_before, not_after ("YYYYMMDDhhmmss", UTC), serial (raw bytes), ca,
 * acme (the 32-byte SHA-256 of the key authorization)}) -> pem | nil,
 * message, "invalid". Self-signed without an issuer. */
static int c_certificate(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_getfield(L, 1, "names");
    int n = lua_istable(L, -1) ? (int)lua_objlen(L, -1) : 0;
    lua_pop(L, 1);
    mbedtls_pk_context key, issuer_key;
    mbedtls_x509_csr csr;
    mbedtls_x509_crt issuer;
    mbedtls_x509write_cert crt;
    mbedtls_pk_init(&key);
    mbedtls_pk_init(&issuer_key);
    mbedtls_x509_csr_init(&csr);
    mbedtls_x509_crt_init(&issuer);
    mbedtls_x509write_crt_init(&crt);
    mbedtls_x509_san_list *nodes = calloc((size_t)(n > 0 ? n : 1), sizeof *nodes);
    unsigned char(*ips)[16] = calloc((size_t)(n > 0 ? n : 1), sizeof *ips);
    unsigned char *buffer = malloc(X509_BUFFER);
    char issuer_name[1024];
    const char *text, *subject = NULL, *not_before = NULL, *not_after = NULL, *serial = NULL, *acme = NULL;
    size_t length, serial_length = 0, acme_length = 0;
    const char *problem = NULL;
    int r = (!nodes || !ips || !buffer) ? MBEDTLS_ERR_X509_ALLOC_FAILED : 0;

    /* The subject's public key: the key's, or the request's. */
    mbedtls_pk_context *subject_key = &key;
    if (r == 0 && string_field(L, 1, "csr", &text, &length)) {
        r = mbedtls_x509_csr_parse(&csr, (const unsigned char *)text, parse_length(text, length));
        subject_key = &csr.pk;
    } else if (r == 0) {
        r = load_key(L, 1, "key", &key);
    }
    /* The issuer: a certificate and its key, or the subject itself. */
    mbedtls_pk_context *signer = &key;
    if (r == 0 && string_field(L, 1, "issuer_cert", &text, &length)) {
        r = crt_parse(&issuer, (const unsigned char *)text, parse_length(text, length));
        if (r == 0)
            r = load_key(L, 1, "issuer_key", &issuer_key);
        if (r == 0 && !key_matches(&issuer.pk, &issuer_key))
            problem = "the issuer's key does not match its certificate";
        if (r == 0 && !problem && mbedtls_x509_dn_gets(issuer_name, sizeof issuer_name, &issuer.subject) < 0)
            problem = "the issuer's name is too long";
        signer = &issuer_key;
    } else if (r == 0 && subject_key != &key) {
        problem = "a certificate for a request needs an issuer";
    }
    string_field(L, 1, "subject", &subject, &length);
    string_field(L, 1, "not_before", &not_before, &length);
    string_field(L, 1, "not_after", &not_after, &length);
    string_field(L, 1, "serial", &serial, &serial_length);
    string_field(L, 1, "acme", &acme, &acme_length);
    lua_getfield(L, 1, "ca");
    int ca = lua_toboolean(L, -1);
    lua_pop(L, 1);

    if (r == 0 && !problem) {
        mbedtls_x509write_crt_set_version(&crt, MBEDTLS_X509_CRT_VERSION_3);
        mbedtls_x509write_crt_set_md_alg(&crt, MBEDTLS_MD_SHA256);
        mbedtls_x509write_crt_set_subject_key(&crt, subject_key);
        mbedtls_x509write_crt_set_issuer_key(&crt, signer);
        r = mbedtls_x509write_crt_set_subject_name(&crt, subject);
    }
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_set_issuer_name(&crt, signer == &key ? subject : issuer_name);
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_set_serial_raw(&crt, (unsigned char *)serial, serial_length);
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_set_validity(&crt, not_before, not_after);
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_set_basic_constraints(&crt, ca, ca ? 0 : -1);
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_set_key_usage(&crt, ca ? MBEDTLS_X509_KU_KEY_CERT_SIGN | MBEDTLS_X509_KU_CRL_SIGN
                                                         : MBEDTLS_X509_KU_DIGITAL_SIGNATURE |
                                                               MBEDTLS_X509_KU_KEY_ENCIPHERMENT);
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_set_subject_key_identifier(&crt);
    if (r == 0 && !problem && signer != &key)
        r = mbedtls_x509write_crt_set_authority_key_identifier(&crt);
    if (r == 0 && !problem && n > 0)
        r = mbedtls_x509write_crt_set_subject_alternative_name(&crt, (san_list(L, 1, nodes, ips, n), nodes));
    if (r == 0 && !problem && acme) {
        /* critical, an OCTET STRING of the digest */
        unsigned char value[34] = {0x04, 0x20};
        memcpy(value + 2, acme, 32);
        r = mbedtls_x509write_crt_set_extension(&crt, ACME_OID, sizeof ACME_OID - 1, 1, value, sizeof value);
    }
    if (r == 0 && !problem)
        r = mbedtls_x509write_crt_pem(&crt, buffer, X509_BUFFER);
    int results = problem ? fail_text(L, "certificate", problem)
                  : r == 0 ? push_pem(L, buffer)
                           : fail_x509(L, "certificate", r);
    mbedtls_x509write_crt_free(&crt);
    mbedtls_x509_crt_free(&issuer);
    mbedtls_x509_csr_free(&csr);
    mbedtls_pk_free(&issuer_key);
    mbedtls_pk_free(&key);
    free(nodes);
    free(ips);
    free(buffer);
    return results;
}

/* core.certificate_info(pem) -> the fields of peer_certificate (the first
 * certificate of the text), with serial and aki (raw bytes: the authority
 * key identifier, ACME's renewal information) and acme_identifier, or nil,
 * message, "invalid". */
static int c_certificate_info(lua_State *L) {
    size_t length;
    const char *text = luaL_checklstring(L, 1, &length);
    mbedtls_x509_crt crt;
    mbedtls_x509_crt_init(&crt);
    unsigned char acme[32];
    int has_acme = 0;
    memset(acme, 0, sizeof acme);
    int r = crt_parse_with(&crt, (const unsigned char *)text, parse_length(text, length), acme);
    if (r != 0) {
        mbedtls_x509_crt_free(&crt);
        return r > 0 ? fail_text(L, "certificate_info", "the certificate could not be parsed")
                     : fail_x509(L, "certificate_info", r);
    }
    for (size_t i = 0; i < sizeof acme; ++i)
        has_acme |= acme[i];
    push_crt_info(L, &crt);
    lua_pushlstring(L, (const char *)crt.serial.p, crt.serial.len);
    lua_setfield(L, -2, "serial");
    if (crt.authority_key_id.keyIdentifier.p) {
        lua_pushlstring(L, (const char *)crt.authority_key_id.keyIdentifier.p, crt.authority_key_id.keyIdentifier.len);
        lua_setfield(L, -2, "aki");
    }
    if (has_acme) {
        lua_pushlstring(L, (const char *)acme, sizeof acme);
        lua_setfield(L, -2, "acme_identifier");
    }
    mbedtls_x509_crt_free(&crt);
    return 1;
}

/* core.csr_info(pem) -> {names = {...}, subject} | nil, message, "invalid":
 * what a request asks for (its signature checked). */
static int c_csr_info(lua_State *L) {
    size_t length;
    const char *text = luaL_checklstring(L, 1, &length);
    mbedtls_x509_csr csr;
    mbedtls_x509_csr_init(&csr);
    int r = mbedtls_x509_csr_parse(&csr, (const unsigned char *)text, parse_length(text, length));
    if (r != 0) {
        mbedtls_x509_csr_free(&csr);
        return fail_x509(L, "csr_info", r);
    }
    /* The request is signed by its own key. */
    unsigned char digest[64];
    size_t digest_length = 0;
    mbedtls_md_type_t md = csr.MBEDTLS_PRIVATE(sig_md);
    psa_algorithm_t alg = md == MBEDTLS_MD_SHA256   ? PSA_ALG_SHA_256
                          : md == MBEDTLS_MD_SHA384 ? PSA_ALG_SHA_384
                          : md == MBEDTLS_MD_SHA512 ? PSA_ALG_SHA_512
                                                    : 0;
    if (!alg || psa_hash_compute(alg, csr.cri.p, csr.cri.len, digest, sizeof digest, &digest_length) != PSA_SUCCESS ||
        mbedtls_pk_verify_ext(csr.MBEDTLS_PRIVATE(sig_pk), &csr.pk, md, digest, digest_length,
                              csr.MBEDTLS_PRIVATE(sig).p, csr.MBEDTLS_PRIVATE(sig).len) != 0) {
        mbedtls_x509_csr_free(&csr);
        return fail_text(L, "csr_info", "the request's signature does not verify");
    }
    char subject[1024];
    lua_createtable(L, 0, 2);
    if (mbedtls_x509_dn_gets(subject, sizeof subject, &csr.subject) >= 0) {
        lua_pushstring(L, subject);
        lua_setfield(L, -2, "subject");
    }
    lua_newtable(L);
    int i = 0;
    for (const mbedtls_x509_sequence *cur = &csr.subject_alt_names; cur && cur->buf.p; cur = cur->next) {
        mbedtls_x509_subject_alternative_name san;
        if (mbedtls_x509_parse_subject_alt_name(&cur->buf, &san) != 0)
            continue;
        if (san.type == MBEDTLS_X509_SAN_DNS_NAME) {
            lua_pushlstring(L, (const char *)san.san.unstructured_name.p, san.san.unstructured_name.len);
            lua_rawseti(L, -2, ++i);
        } else if (san.type == MBEDTLS_X509_SAN_IP_ADDRESS) {
            char ip[INET6_ADDRSTRLEN];
            size_t n = san.san.unstructured_name.len;
            if ((n == 4 || n == 16) && inet_ntop(n == 4 ? AF_INET : AF_INET6, san.san.unstructured_name.p, ip, sizeof ip)) {
                lua_pushstring(L, ip);
                lua_rawseti(L, -2, ++i);
            }
        }
        mbedtls_x509_free_subject_alt_name(&san);
    }
    lua_setfield(L, -2, "names");
    mbedtls_x509_csr_free(&csr);
    return 1;
}

int luaopen_std_crypto_native_tls(lua_State *L) {
    static const luaL_Reg functions[] = {{"config", c_config},           {"roots", c_roots}, {"csr", c_csr},
                                              {"certificate", c_certificate}, {"csr_info", c_csr_info},
                                              {"certificate_info", c_certificate_info}, {NULL, NULL}};
    static const luaL_Reg config_methods[] = {{"conn", config_conn}, {NULL, NULL}};
    static const luaL_Reg conn_methods[] = {
        {"handshake", conn_handshake},
        {"recv", conn_recv},
        {"send", conn_send},
        {"close_notify", conn_close_notify},
        {"free", conn_close},
        {"info", conn_info},
        {"session", conn_session},
        {"peer_certificate", conn_peer_certificate},
        {NULL, NULL},
    };
    psa_status_t status = psa_crypto_init();
    if (status != PSA_SUCCESS)
        return luaL_error(L, "@std.tls: psa_crypto_init failed (PSA status %d)", (int)status);
    luaL_newmetatable(L, CONFIG_META);
    lua_pushcfunction(L, config_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, config_methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    luaL_newmetatable(L, CONN_META);
    lua_pushcfunction(L, conn_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, conn_methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
