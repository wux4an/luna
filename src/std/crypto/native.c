/*
 *  _____________________________________
 * / luna/src/std/crypto/native.c        \
 * |                                     |
 * | @std.crypto core: TF-PSA-Crypto and |
 * | Monocypher primitives               |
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

#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/random.h>

#include "monocypher.h" /* deps/monocypher */
#include "psa/crypto.h" /* deps/tfpsa (TF-PSA-Crypto, configured by crypto_config.h) */

/* The core of @std.crypto (docs/specs/std-crypto.md, @std.crypto.native).
 * TF-PSA-Crypto (the PSA API of Mbed TLS 4.x) does the SHA family, HMAC,
 * HKDF, PBKDF2, ChaCha20-Poly1305 and AES-GCM; Monocypher does BLAKE2b and
 * XChaCha20-Poly1305. Functions return raw bytes;
 * crypto.lua handles options, hex and argument checks that need no C. */

/* --- randomness ------------------------------------------------------------ */

static int system_random(void *buffer, size_t n) {
    unsigned char *p = (unsigned char *)buffer;
    while (n) {
        ssize_t got = getrandom(p, n, 0);
        if (got < 0) {
            if (errno == EINTR)
                continue;
            return -1;
        }
        p += got;
        n -= (size_t)got;
    }
    return 0;
}

/* TF-PSA-Crypto's random generator (MBEDTLS_PSA_CRYPTO_EXTERNAL_RNG):
 * getrandom(2) is already a cryptographic generator. */
psa_status_t mbedtls_psa_external_get_random(mbedtls_psa_external_random_context_t *context, uint8_t *output,
                                             size_t output_size, size_t *output_length) {
    (void)context;
    if (system_random(output, output_size) != 0)
        return PSA_ERROR_INSUFFICIENT_ENTROPY;
    *output_length = output_size;
    return PSA_SUCCESS;
}

static int c_random(lua_State *L) {
    lua_Integer n = luaL_checkinteger(L, 1);
    luaL_argcheck(L, n >= 0, 1, "count must not be negative");
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    while (n > 0) {
        char chunk[256];
        size_t take = n < (lua_Integer)sizeof chunk ? (size_t)n : sizeof chunk;
        if (system_random(chunk, take) != 0)
            return luaL_error(L, "crypto.random: getrandom failed: %s", strerror(errno));
        luaL_addlstring(&b, chunk, take);
        n -= (lua_Integer)take;
    }
    luaL_pushresult(&b);
    return 1;
}

/* --- algorithms ------------------------------------------------------------ */

#define BLAKE2B ((psa_algorithm_t)0) /* not PSA: Monocypher */

typedef struct {
    const char *name;
    psa_algorithm_t alg;
} Algorithm;

static const Algorithm algorithms[] = {
    {"md5", PSA_ALG_MD5},           {"sha1", PSA_ALG_SHA_1},         {"sha224", PSA_ALG_SHA_224},
    {"sha256", PSA_ALG_SHA_256},    {"sha384", PSA_ALG_SHA_384},     {"sha512", PSA_ALG_SHA_512},
    {"sha3_224", PSA_ALG_SHA3_224}, {"sha3_256", PSA_ALG_SHA3_256}, {"sha3_384", PSA_ALG_SHA3_384},
    {"sha3_512", PSA_ALG_SHA3_512}, {"blake2b", BLAKE2B},            {NULL, 0},
};

/* The algorithm named at `index`; raises for an unknown name. */
static psa_algorithm_t check_algorithm(lua_State *L, int index, const char *func) {
    const char *name = luaL_checkstring(L, index);
    for (const Algorithm *a = algorithms; a->name; ++a)
        if (strcmp(a->name, name) == 0)
            return a->alg;
    luaL_error(L, "%s: unknown algorithm '%s'", func, name);
    return 0;
}

static const char *check_bytes(lua_State *L, int index, size_t *length) {
    if (lua_type(L, index) != LUA_TSTRING)
        luaL_typerror(L, index, "string");
    return lua_tolstring(L, index, length);
}

static int psa_fail(lua_State *L, const char *func, psa_status_t status) {
    return luaL_error(L, "%s: failed (PSA status %d)", func, (int)status);
}

/* --- hashes ---------------------------------------------------------------- */

/* core.hash(alg, data, size) -> raw digest (size: BLAKE2b's, 1..64). */
static int c_hash(lua_State *L) {
    psa_algorithm_t alg = check_algorithm(L, 1, "crypto.hash");
    size_t n;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 2, &n);
    uint8_t digest[PSA_HASH_MAX_SIZE > 64 ? PSA_HASH_MAX_SIZE : 64];
    size_t length;
    if (alg == BLAKE2B) {
        length = (size_t)luaL_optinteger(L, 3, 64);
        crypto_blake2b(digest, length, data, n);
    } else {
        psa_status_t status = psa_hash_compute(alg, data, n, digest, sizeof digest, &length);
        if (status != PSA_SUCCESS)
            return psa_fail(L, "crypto.hash", status);
    }
    lua_pushlstring(L, (const char *)digest, length);
    return 1;
}

#define HASHER_META "luna.crypto.hasher"

typedef struct {
    psa_algorithm_t alg; /* BLAKE2B: Monocypher */
    size_t size;
    union {
        psa_hash_operation_t psa;
        crypto_blake2b_ctx blake2b;
    } op;
} Hasher;

static Hasher *check_hasher(lua_State *L) {
    return (Hasher *)luaL_checkudata(L, 1, HASHER_META);
}

static int hasher_gc(lua_State *L) {
    Hasher *h = check_hasher(L);
    if (h->alg != BLAKE2B)
        psa_hash_abort(&h->op.psa);
    return 0;
}

/* core.hasher(alg, size) */
static int c_hasher(lua_State *L) {
    psa_algorithm_t alg = check_algorithm(L, 1, "crypto.hasher");
    Hasher *h = (Hasher *)lua_newuserdata(L, sizeof *h);
    memset(h, 0, sizeof *h);
    h->alg = BLAKE2B; /* nothing to abort until set up */
    luaL_getmetatable(L, HASHER_META);
    lua_setmetatable(L, -2);
    if (alg == BLAKE2B) {
        h->size = (size_t)luaL_optinteger(L, 2, 64);
        crypto_blake2b_init(&h->op.blake2b, h->size);
    } else {
        h->op.psa = psa_hash_operation_init();
        psa_status_t status = psa_hash_setup(&h->op.psa, alg);
        if (status != PSA_SUCCESS)
            return psa_fail(L, "crypto.hasher", status);
        h->alg = alg;
    }
    return 1;
}

static int hasher_update(lua_State *L) {
    Hasher *h = check_hasher(L);
    size_t n;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 2, &n);
    if (h->alg == BLAKE2B) {
        crypto_blake2b_update(&h->op.blake2b, data, n);
    } else {
        psa_status_t status = psa_hash_update(&h->op.psa, data, n);
        if (status != PSA_SUCCESS)
            return psa_fail(L, "hasher:update", status);
    }
    lua_settop(L, 1);
    return 1;
}

/* The digest so far, from a copy of the state: the stream goes on. */
static int hasher_digest(lua_State *L) {
    Hasher *h = check_hasher(L);
    uint8_t digest[PSA_HASH_MAX_SIZE > 64 ? PSA_HASH_MAX_SIZE : 64];
    size_t length;
    if (h->alg == BLAKE2B) {
        crypto_blake2b_ctx copy = h->op.blake2b;
        crypto_blake2b_final(&copy, digest);
        length = h->size;
    } else {
        psa_hash_operation_t copy = psa_hash_operation_init();
        psa_status_t status = psa_hash_clone(&h->op.psa, &copy);
        if (status == PSA_SUCCESS)
            status = psa_hash_finish(&copy, digest, sizeof digest, &length);
        psa_hash_abort(&copy);
        if (status != PSA_SUCCESS)
            return psa_fail(L, "hasher:digest", status);
    }
    lua_pushlstring(L, (const char *)digest, length);
    return 1;
}

/* --- MACs ------------------------------------------------------------------ */

/* An HMAC key, imported for one call. PSA rejects empty keys; HMAC pads a
 * short key with zeros, so the empty key is the same key as "\0". */
static psa_status_t import_hmac_key(const uint8_t *key, size_t n, psa_algorithm_t alg, psa_key_id_t *id) {
    static const uint8_t zero = 0;
    if (n == 0) {
        key = &zero;
        n = 1;
    }
    psa_key_attributes_t attributes = psa_key_attributes_init();
    psa_set_key_type(&attributes, PSA_KEY_TYPE_HMAC);
    psa_set_key_usage_flags(&attributes, PSA_KEY_USAGE_SIGN_MESSAGE);
    psa_set_key_algorithm(&attributes, alg);
    psa_status_t status = psa_import_key(&attributes, key, n, id);
    psa_reset_key_attributes(&attributes);
    return status;
}

/* core.hmac(alg, key, data, size) -> raw MAC (blake2b: keyed BLAKE2b). */
static int c_hmac(lua_State *L) {
    psa_algorithm_t hash = check_algorithm(L, 1, "crypto.hmac");
    size_t nkey, n;
    const uint8_t *key = (const uint8_t *)check_bytes(L, 2, &nkey);
    const uint8_t *data = (const uint8_t *)check_bytes(L, 3, &n);
    uint8_t mac[PSA_MAC_MAX_SIZE > 64 ? PSA_MAC_MAX_SIZE : 64];
    size_t length;
    if (hash == BLAKE2B) {
        if (nkey > 64)
            return luaL_error(L, "crypto.hmac: a blake2b key has at most 64 bytes");
        length = (size_t)luaL_optinteger(L, 4, 64);
        crypto_blake2b_keyed(mac, length, key, nkey, data, n);
    } else {
        psa_algorithm_t alg = PSA_ALG_HMAC(hash);
        psa_key_id_t id;
        psa_status_t status = import_hmac_key(key, nkey, alg, &id);
        if (status == PSA_SUCCESS) {
            status = psa_mac_compute(id, alg, data, n, mac, sizeof mac, &length);
            psa_destroy_key(id);
        }
        if (status != PSA_SUCCESS)
            return psa_fail(L, "crypto.hmac", status);
    }
    lua_pushlstring(L, (const char *)mac, length);
    return 1;
}

/* core.equal(a, b): constant time in the length of the strings. */
static int c_equal(lua_State *L) {
    size_t na, nb;
    const unsigned char *a = (const unsigned char *)check_bytes(L, 1, &na);
    const unsigned char *b = (const unsigned char *)check_bytes(L, 2, &nb);
    size_t n = na > nb ? na : nb;
    volatile unsigned char diff = (unsigned char)(na != nb);
    for (size_t i = 0; i < n; ++i)
        diff |= (unsigned char)((i < na ? a[i] : 0) ^ (i < nb ? b[i] : 0));
    lua_pushboolean(L, diff == 0);
    return 1;
}

/* --- key derivation -------------------------------------------------------- */

/* Pushes `length` bytes derived by the operation, then aborts it. */
static int push_derived(lua_State *L, psa_key_derivation_operation_t *op, psa_status_t status, size_t length,
                        const char *func) {
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    while (status == PSA_SUCCESS && length > 0) {
        uint8_t chunk[256];
        size_t take = length < sizeof chunk ? length : sizeof chunk;
        status = psa_key_derivation_output_bytes(op, chunk, take);
        if (status == PSA_SUCCESS)
            luaL_addlstring(&b, (const char *)chunk, take);
        length -= take;
    }
    psa_key_derivation_abort(op);
    if (status != PSA_SUCCESS)
        return psa_fail(L, func, status);
    luaL_pushresult(&b);
    return 1;
}

/* core.hkdf(alg, ikm, salt, info, length) */
static int c_hkdf(lua_State *L) {
    psa_algorithm_t hash = check_algorithm(L, 1, "crypto.hkdf");
    size_t nikm, nsalt, ninfo;
    const uint8_t *ikm = (const uint8_t *)check_bytes(L, 2, &nikm);
    const uint8_t *salt = (const uint8_t *)check_bytes(L, 3, &nsalt);
    const uint8_t *info = (const uint8_t *)check_bytes(L, 4, &ninfo);
    size_t length = (size_t)luaL_checkinteger(L, 5);
    psa_key_derivation_operation_t op = psa_key_derivation_operation_init();
    psa_status_t status = psa_key_derivation_setup(&op, PSA_ALG_HKDF(hash));
    if (status == PSA_SUCCESS)
        status = psa_key_derivation_input_bytes(&op, PSA_KEY_DERIVATION_INPUT_SALT, salt, nsalt);
    if (status == PSA_SUCCESS)
        status = psa_key_derivation_input_bytes(&op, PSA_KEY_DERIVATION_INPUT_SECRET, ikm, nikm);
    if (status == PSA_SUCCESS)
        status = psa_key_derivation_input_bytes(&op, PSA_KEY_DERIVATION_INPUT_INFO, info, ninfo);
    return push_derived(L, &op, status, length, "crypto.hkdf");
}

/* core.pbkdf2(alg, password, salt, iterations, length) */
static int c_pbkdf2(lua_State *L) {
    static const uint8_t zero = 0;
    psa_algorithm_t hash = check_algorithm(L, 1, "crypto.pbkdf2");
    size_t npassword, nsalt;
    const uint8_t *password = (const uint8_t *)check_bytes(L, 2, &npassword);
    const uint8_t *salt = (const uint8_t *)check_bytes(L, 3, &nsalt);
    lua_Integer iterations = luaL_checkinteger(L, 4);
    size_t length = (size_t)luaL_checkinteger(L, 5);
    if (npassword == 0) { /* the password is an HMAC key: see import_hmac_key */
        password = &zero;
        npassword = 1;
    }
    psa_key_derivation_operation_t op = psa_key_derivation_operation_init();
    psa_status_t status = psa_key_derivation_setup(&op, PSA_ALG_PBKDF2_HMAC(hash));
    if (status == PSA_SUCCESS)
        status = psa_key_derivation_input_integer(&op, PSA_KEY_DERIVATION_INPUT_COST, (uint64_t)iterations);
    if (status == PSA_SUCCESS)
        status = psa_key_derivation_input_bytes(&op, PSA_KEY_DERIVATION_INPUT_SALT, salt, nsalt);
    if (status == PSA_SUCCESS)
        status = psa_key_derivation_input_bytes(&op, PSA_KEY_DERIVATION_INPUT_PASSWORD, password, npassword);
    return push_derived(L, &op, status, length, "crypto.pbkdf2");
}

/* --- authenticated encryption --------------------------------------------- */

static const char *const aead_names[] = {"xchacha20_poly1305", "chacha20_poly1305", "aes_gcm", NULL};
enum { XCHACHA20_POLY1305, CHACHA20_POLY1305, AES_GCM };
#define TAG_SIZE 16

/* A key for one AEAD call (ChaCha20-Poly1305 or AES-GCM). */
static psa_status_t import_aead_key(int kind, const uint8_t *key, size_t n, psa_algorithm_t *alg, psa_key_id_t *id) {
    *alg = kind == AES_GCM ? PSA_ALG_GCM : PSA_ALG_CHACHA20_POLY1305;
    psa_key_attributes_t attributes = psa_key_attributes_init();
    psa_set_key_type(&attributes, kind == AES_GCM ? PSA_KEY_TYPE_AES : PSA_KEY_TYPE_CHACHA20);
    psa_set_key_usage_flags(&attributes, PSA_KEY_USAGE_ENCRYPT | PSA_KEY_USAGE_DECRYPT);
    psa_set_key_algorithm(&attributes, *alg);
    psa_status_t status = psa_import_key(&attributes, key, n, id);
    psa_reset_key_attributes(&attributes);
    return status;
}

/* core.aead_encrypt(kind, key, nonce, plaintext, aad) -> ciphertext .. tag.
 * crypto.lua checks the key and nonce sizes. */
static int c_aead_encrypt(lua_State *L) {
    int kind = luaL_checkoption(L, 1, NULL, aead_names);
    size_t nkey, nnonce, n, naad;
    const uint8_t *key = (const uint8_t *)check_bytes(L, 2, &nkey);
    const uint8_t *nonce = (const uint8_t *)check_bytes(L, 3, &nnonce);
    const uint8_t *plain = (const uint8_t *)check_bytes(L, 4, &n);
    const uint8_t *aad = (const uint8_t *)check_bytes(L, 5, &naad);
    uint8_t *out = (uint8_t *)lua_newuserdata(L, n + TAG_SIZE); /* collected later */
    size_t length = n + TAG_SIZE;
    if (kind == XCHACHA20_POLY1305) {
        crypto_aead_lock(out, out + n, key, nonce, aad, naad, plain, n);
    } else {
        psa_algorithm_t alg;
        psa_key_id_t id;
        psa_status_t status = import_aead_key(kind, key, nkey, &alg, &id);
        if (status == PSA_SUCCESS) {
            status = psa_aead_encrypt(id, alg, nonce, nnonce, aad, naad, plain, n, out, n + TAG_SIZE, &length);
            psa_destroy_key(id);
        }
        if (status != PSA_SUCCESS)
            return psa_fail(L, "encrypt", status);
    }
    lua_pushlstring(L, (const char *)out, length);
    return 1;
}

/* core.aead_decrypt(kind, key, nonce, ciphertext_and_tag, aad) -> plaintext,
 * or nil when authentication fails (wrong key, data, nonce or aad). */
static int c_aead_decrypt(lua_State *L) {
    int kind = luaL_checkoption(L, 1, NULL, aead_names);
    size_t nkey, nnonce, n, naad;
    const uint8_t *key = (const uint8_t *)check_bytes(L, 2, &nkey);
    const uint8_t *nonce = (const uint8_t *)check_bytes(L, 3, &nnonce);
    const uint8_t *sealed = (const uint8_t *)check_bytes(L, 4, &n);
    const uint8_t *aad = (const uint8_t *)check_bytes(L, 5, &naad);
    if (n < TAG_SIZE) {
        lua_pushnil(L);
        return 1;
    }
    size_t text = n - TAG_SIZE, length = text;
    uint8_t *out = (uint8_t *)lua_newuserdata(L, text ? text : 1);
    int ok;
    if (kind == XCHACHA20_POLY1305) {
        ok = crypto_aead_unlock(out, sealed + text, key, nonce, aad, naad, sealed, text) == 0;
    } else {
        psa_algorithm_t alg;
        psa_key_id_t id;
        psa_status_t status = import_aead_key(kind, key, nkey, &alg, &id);
        if (status != PSA_SUCCESS)
            return psa_fail(L, "decrypt", status);
        status = psa_aead_decrypt(id, alg, nonce, nnonce, aad, naad, sealed, n, out, text ? text : 1, &length);
        psa_destroy_key(id);
        if (status != PSA_SUCCESS && status != PSA_ERROR_INVALID_SIGNATURE)
            return psa_fail(L, "decrypt", status);
        ok = status == PSA_SUCCESS;
    }
    if (!ok) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushlstring(L, (const char *)out, length);
    return 1;
}

/* The digest size of a hash (for crypto.lua's defaults and limits). */
static int c_hash_size(lua_State *L) {
    psa_algorithm_t alg = check_algorithm(L, 1, "crypto");
    lua_pushinteger(L, alg == BLAKE2B ? 64 : (lua_Integer)PSA_HASH_LENGTH(alg));
    return 1;
}

int luaopen_std_crypto_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"random", c_random}, {"hash", c_hash}, {"hasher", c_hasher}, {"hmac", c_hmac},           {"equal", c_equal},
        {"hkdf", c_hkdf},     {"pbkdf2", c_pbkdf2}, {"hash_size", c_hash_size}, {"aead_encrypt", c_aead_encrypt},
        {"aead_decrypt", c_aead_decrypt}, {NULL, NULL},
    };
    static const luaL_Reg hasher_methods[] = {{"update", hasher_update}, {"digest", hasher_digest}, {NULL, NULL}};
    psa_status_t status = psa_crypto_init();
    if (status != PSA_SUCCESS)
        return luaL_error(L, "@std.crypto: psa_crypto_init failed (PSA status %d)", (int)status);
    luaL_newmetatable(L, HASHER_META);
    lua_pushcfunction(L, hasher_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, hasher_methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
