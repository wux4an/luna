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
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>

#include "crypt_blowfish.h" /* deps/crypt_blowfish */
#include "monocypher-ed25519.h" /* deps/monocypher */
#include "monocypher.h"
#include "mbedtls/base64.h" /* deps/tfpsa (TF-PSA-Crypto, configured by crypto_config.h) */
#include "mbedtls/pk.h"
#include "mbedtls/psa_util.h"
#include "psa/crypto.h"

/* The core of @std.crypto (internals/specs/std-crypto.md, @std.crypto.native).
 * TF-PSA-Crypto (the PSA API of Mbed TLS 4.x) does the SHA family, HMAC,
 * HKDF, PBKDF2, ChaCha20-Poly1305, AES-GCM, ECDSA, RSA and key files;
 * Monocypher does BLAKE2b, XChaCha20-Poly1305, Ed25519 and X25519. Functions return raw bytes;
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

/* --- passwords ------------------------------------------------------------ */

/* core.argon2id(password, salt, memory_kib, iterations, lanes, length, key,
 * ad) -> raw hash. crypto.lua checks the parameters. The lanes are computed
 * one after the other (Monocypher), with the same result as in parallel. */
static int c_argon2id(lua_State *L) {
    size_t npassword, nsalt, nkey, nad;
    const uint8_t *password = (const uint8_t *)check_bytes(L, 1, &npassword);
    const uint8_t *salt = (const uint8_t *)check_bytes(L, 2, &nsalt);
    lua_Integer memory = luaL_checkinteger(L, 3), iterations = luaL_checkinteger(L, 4);
    lua_Integer lanes = luaL_checkinteger(L, 5), length = luaL_checkinteger(L, 6);
    const uint8_t *key = (const uint8_t *)check_bytes(L, 7, &nkey);
    const uint8_t *ad = (const uint8_t *)check_bytes(L, 8, &nad);
    uint8_t *hash = (uint8_t *)lua_newuserdata(L, (size_t)length);
    void *work = malloc((size_t)memory * 1024);
    if (!work)
        return luaL_error(L, "crypto.argon2id: cannot allocate %d KiB", (int)memory);
    crypto_argon2_config config = {CRYPTO_ARGON2_ID, (uint32_t)memory, (uint32_t)iterations, (uint32_t)lanes};
    crypto_argon2_inputs inputs = {password, salt, (uint32_t)npassword, (uint32_t)nsalt};
    crypto_argon2_extras extras = {key, ad, (uint32_t)nkey, (uint32_t)nad};
    crypto_argon2(hash, (uint32_t)length, work, config, inputs, extras);
    crypto_wipe(work, (size_t)memory * 1024);
    free(work);
    lua_pushlstring(L, (const char *)hash, (size_t)length);
    crypto_wipe(hash, (size_t)length);
    return 1;
}

/* core.bcrypt_check(password, hash) -> boolean, or nil for a malformed
 * hash. As bcrypt, only the first 72 bytes of the password count, and it
 * ends at a NUL byte. */
static int c_bcrypt_check(lua_State *L) {
    size_t npassword, nhash;
    const char *password = check_bytes(L, 1, &npassword);
    const char *hash = check_bytes(L, 2, &nhash);
    char output[7 + 22 + 31 + 1];
    if (nhash != 60 || !_crypt_blowfish_rn(password, hash, output, sizeof output)) {
        lua_pushnil(L);
        return 1;
    }
    volatile unsigned char diff = 0;
    for (size_t i = 0; i < 60; ++i)
        diff |= (unsigned char)(output[i] ^ hash[i]);
    crypto_wipe(output, sizeof output);
    lua_pushboolean(L, diff == 0);
    return 1;
}

/* --- Ed25519, X25519 (Monocypher) ----------------------------------------- */

/* core.ed25519_keypair(seed32) -> secret (64: seed .. public), public (32) */
static int c_ed25519_keypair(lua_State *L) {
    size_t n;
    const uint8_t *given = (const uint8_t *)check_bytes(L, 1, &n);
    if (n != 32)
        return luaL_error(L, "crypto.ed25519.keypair: the seed must have 32 bytes");
    uint8_t seed[32], secret[64], public[32];
    memcpy(seed, given, 32); /* Monocypher wipes the seed it is given */
    crypto_ed25519_key_pair(secret, public, seed);
    lua_pushlstring(L, (const char *)secret, 64);
    lua_pushlstring(L, (const char *)public, 32);
    crypto_wipe(secret, sizeof secret);
    return 2;
}

static int c_ed25519_sign(lua_State *L) {
    size_t nsecret, n;
    const uint8_t *secret = (const uint8_t *)check_bytes(L, 1, &nsecret);
    const uint8_t *message = (const uint8_t *)check_bytes(L, 2, &n);
    if (nsecret != 64)
        return luaL_error(L, "crypto.ed25519.sign: the secret key must have 64 bytes");
    uint8_t signature[64];
    crypto_ed25519_sign(signature, secret, message, n);
    lua_pushlstring(L, (const char *)signature, 64);
    return 1;
}

/* A malformed signature or key verifies as false. */
static int c_ed25519_verify(lua_State *L) {
    size_t npublic, n, nsig;
    const uint8_t *public = (const uint8_t *)check_bytes(L, 1, &npublic);
    const uint8_t *message = (const uint8_t *)check_bytes(L, 2, &n);
    const uint8_t *signature = (const uint8_t *)check_bytes(L, 3, &nsig);
    lua_pushboolean(L, npublic == 32 && nsig == 64 && crypto_ed25519_check(signature, public, message, n) == 0);
    return 1;
}

static int c_x25519_public(lua_State *L) {
    size_t n;
    const uint8_t *secret = (const uint8_t *)check_bytes(L, 1, &n);
    if (n != 32)
        return luaL_error(L, "crypto.x25519: the secret key must have 32 bytes");
    uint8_t public[32];
    crypto_x25519_public_key(public, secret);
    lua_pushlstring(L, (const char *)public, 32);
    return 1;
}

/* core.x25519(secret, peer_public) -> shared secret, or nil when it is all
 * zeros (the peer sent a low-order point). */
static int c_x25519(lua_State *L) {
    size_t nsecret, npublic;
    const uint8_t *secret = (const uint8_t *)check_bytes(L, 1, &nsecret);
    const uint8_t *peer = (const uint8_t *)check_bytes(L, 2, &npublic);
    if (nsecret != 32 || npublic != 32)
        return luaL_error(L, "crypto.x25519.shared: keys must have 32 bytes");
    uint8_t shared[32], zero[32] = {0};
    crypto_x25519(shared, secret, peer);
    if (crypto_verify32(shared, zero) == 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushlstring(L, (const char *)shared, 32);
    crypto_wipe(shared, sizeof shared);
    return 1;
}

static int c_base64_encode(lua_State *L) {
    size_t n, length;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 1, &n);
    size_t size = 4 * ((n + 2) / 3) + 1;
    uint8_t *out = (uint8_t *)lua_newuserdata(L, size);
    if (mbedtls_base64_encode(out, size, &length, data, n) != 0)
        return luaL_error(L, "crypto: base64 failed");
    lua_pushlstring(L, (const char *)out, length);
    return 1;
}

/* -> bytes, or nil for invalid base64 */
static int c_base64_decode(lua_State *L) {
    size_t n, length;
    const uint8_t *text = (const uint8_t *)check_bytes(L, 1, &n);
    uint8_t *out = (uint8_t *)lua_newuserdata(L, n / 4 * 3 + 3);
    if (mbedtls_base64_decode(out, n / 4 * 3 + 3, &length, text, n) != 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushlstring(L, (const char *)out, length);
    return 1;
}

/* --- RSA and ECDSA keys ---------------------------------------------------- */

/* The key material in PSA's export format (RSA: PKCS#1 DER; ECC: the
 * private scalar or the uncompressed point). Each operation imports it with
 * the exact policy it needs (PSA keys allow one algorithm: PSS, PKCS#1 and
 * OAEP cannot share one) and destroys it afterwards. */
#define KEY_META "luna.crypto.key"
#define MAX_KEY 4096 /* bytes of material: RSA 8192 is about 4.7 KB in DER */

typedef struct {
    psa_key_type_t type;
    size_t bits;
    size_t length;
    uint8_t material[];
} Key;

static Key *check_key(lua_State *L, int index) {
    return (Key *)luaL_checkudata(L, index, KEY_META);
}

static Key *push_key(lua_State *L, psa_key_type_t type, size_t bits, const uint8_t *material, size_t length) {
    Key *key = (Key *)lua_newuserdata(L, sizeof(Key) + length);
    key->type = type;
    key->bits = bits;
    key->length = length;
    memcpy(key->material, material, length);
    luaL_getmetatable(L, KEY_META);
    lua_setmetatable(L, -2);
    return key;
}

static int key_gc(lua_State *L) {
    Key *key = check_key(L, 1);
    mbedtls_platform_zeroize(key->material, key->length);
    return 0;
}

static psa_status_t import_key(const Key *key, psa_key_usage_t usage, psa_algorithm_t alg, psa_key_id_t *id) {
    psa_key_attributes_t attributes = psa_key_attributes_init();
    psa_set_key_type(&attributes, key->type);
    psa_set_key_bits(&attributes, key->bits);
    psa_set_key_usage_flags(&attributes, usage);
    psa_set_key_algorithm(&attributes, alg);
    psa_status_t status = psa_import_key(&attributes, key->material, key->length, id);
    psa_reset_key_attributes(&attributes);
    return status;
}

/* Pushes a Key with the material of the PSA key `id` (exportable). */
static int push_exported(lua_State *L, psa_key_id_t id, int public_only) {
    psa_key_attributes_t attributes = psa_key_attributes_init();
    psa_status_t status = psa_get_key_attributes(id, &attributes);
    uint8_t *buffer = (uint8_t *)malloc(MAX_KEY);
    size_t length = 0;
    psa_key_type_t type = psa_get_key_type(&attributes);
    size_t bits = psa_get_key_bits(&attributes);
    psa_reset_key_attributes(&attributes);
    if (!buffer)
        status = PSA_ERROR_INSUFFICIENT_MEMORY;
    if (status == PSA_SUCCESS) {
        if (public_only && PSA_KEY_TYPE_IS_KEY_PAIR(type)) {
            status = psa_export_public_key(id, buffer, MAX_KEY, &length);
            type = PSA_KEY_TYPE_PUBLIC_KEY_OF_KEY_PAIR(type);
        } else {
            status = psa_export_key(id, buffer, MAX_KEY, &length);
        }
    }
    if (status == PSA_SUCCESS)
        push_key(L, type, bits, buffer, length);
    if (buffer) {
        mbedtls_platform_zeroize(buffer, MAX_KEY);
        free(buffer);
    }
    return status == PSA_SUCCESS ? 1 : psa_fail(L, "crypto key", status);
}

/* core.key_generate("ecdsa", bits) / ("rsa", bits) */
static int c_key_generate(lua_State *L) {
    static const char *const kinds[] = {"ecdsa", "rsa", NULL};
    int rsa = luaL_checkoption(L, 1, NULL, kinds);
    size_t bits = (size_t)luaL_checkinteger(L, 2);
    psa_key_attributes_t attributes = psa_key_attributes_init();
    psa_set_key_type(&attributes, rsa ? PSA_KEY_TYPE_RSA_KEY_PAIR : PSA_KEY_TYPE_ECC_KEY_PAIR(PSA_ECC_FAMILY_SECP_R1));
    psa_set_key_bits(&attributes, bits);
    psa_set_key_usage_flags(&attributes, PSA_KEY_USAGE_EXPORT);
    psa_key_id_t id;
    psa_status_t status = psa_generate_key(&attributes, &id);
    psa_reset_key_attributes(&attributes);
    if (status != PSA_SUCCESS)
        return psa_fail(L, "crypto keypair", status);
    int result = push_exported(L, id, 0);
    psa_destroy_key(id);
    return result;
}

/* core.key_load(data, password?) -> Key, or nil, message */
static int c_key_load(lua_State *L) {
    size_t n, npassword = 0;
    const char *data = check_bytes(L, 1, &n);
    const char *password = lua_isnoneornil(L, 2) ? NULL : check_bytes(L, 2, &npassword);
    if (password && npassword == 0)
        password = NULL; /* the library does not support empty passwords */
    /* PEM must be NUL-terminated and its length must count the NUL. */
    uint8_t *buffer = (uint8_t *)lua_newuserdata(L, n + 1);
    memcpy(buffer, data, n);
    buffer[n] = 0;
    size_t length = memchr(data, 0, n) == NULL && strstr((const char *)buffer, "-----BEGIN") ? n + 1 : n;
    mbedtls_pk_context pk;
    mbedtls_pk_init(&pk);
    int ret = mbedtls_pk_parse_key(&pk, buffer, length, (const uint8_t *)password, npassword);
    int private = ret == 0;
    if (ret == MBEDTLS_ERR_PK_PASSWORD_REQUIRED || ret == MBEDTLS_ERR_PK_PASSWORD_MISMATCH) {
        mbedtls_pk_free(&pk);
        lua_pushnil(L);
        lua_pushstring(L, ret == MBEDTLS_ERR_PK_PASSWORD_REQUIRED ? "the key is encrypted: a password is needed"
                                                                  : "wrong password");
        return 2;
    }
    if (ret != 0) {
        mbedtls_pk_free(&pk);
        mbedtls_pk_init(&pk);
        ret = mbedtls_pk_parse_public_key(&pk, buffer, length);
    }
    if (ret != 0) {
        mbedtls_pk_free(&pk);
        lua_pushnil(L);
        lua_pushstring(L, "not an RSA, EC or Ed25519 key in PEM or DER");
        return 2;
    }
    psa_key_attributes_t attributes = psa_key_attributes_init();
    ret = mbedtls_pk_get_psa_attributes(&pk, private ? PSA_KEY_USAGE_SIGN_HASH : PSA_KEY_USAGE_VERIFY_HASH,
                                        &attributes);
    psa_key_id_t id = 0;
    if (ret == 0) {
        psa_set_key_usage_flags(&attributes, PSA_KEY_USAGE_EXPORT);
        ret = mbedtls_pk_import_into_psa(&pk, &attributes, &id);
    }
    psa_reset_key_attributes(&attributes);
    mbedtls_pk_free(&pk);
    if (ret != 0) {
        lua_pushnil(L);
        lua_pushstring(L, "unsupported key (RSA, P-256, P-384, P-521 and Ed25519 are)");
        return 2;
    }
    int result = push_exported(L, id, 0);
    psa_destroy_key(id);
    return result;
}

/* key:info() -> kind, curve, bits, private */
static int key_info(lua_State *L) {
    Key *key = check_key(L, 1);
    int rsa = PSA_KEY_TYPE_IS_RSA(key->type);
    lua_pushstring(L, rsa ? "rsa" : "ecdsa");
    if (rsa)
        lua_pushnil(L);
    else
        lua_pushfstring(L, "P-%d", (int)key->bits);
    lua_pushinteger(L, (lua_Integer)key->bits);
    lua_pushboolean(L, PSA_KEY_TYPE_IS_KEY_PAIR(key->type));
    return 4;
}

/* key:public() -> the public half */
static int key_public(lua_State *L) {
    Key *key = check_key(L, 1);
    if (!PSA_KEY_TYPE_IS_KEY_PAIR(key->type)) {
        lua_settop(L, 1);
        return 1;
    }
    psa_key_id_t id;
    psa_status_t status = import_key(key, PSA_KEY_USAGE_EXPORT, 0, &id);
    if (status != PSA_SUCCESS)
        return psa_fail(L, "key:public", status);
    int result = push_exported(L, id, 1);
    psa_destroy_key(id);
    return result;
}

static const char *const schemes[] = {"pss", "pkcs1", "ecdsa", NULL};
enum { PSS, PKCS1, ECDSA };

static psa_algorithm_t signature_alg(int scheme, psa_algorithm_t hash, int verify) {
    switch (scheme) {
    case PSS: return verify ? PSA_ALG_RSA_PSS_ANY_SALT(hash) : PSA_ALG_RSA_PSS(hash);
    case PKCS1: return PSA_ALG_RSA_PKCS1V15_SIGN(hash);
    default: return verify ? PSA_ALG_ECDSA(hash) : PSA_ALG_DETERMINISTIC_ECDSA(hash);
    }
}

/* key:sign(hash, scheme, data, der) -> signature (ECDSA: DER or raw r||s) */
static int key_sign(lua_State *L) {
    Key *key = check_key(L, 1);
    psa_algorithm_t hash = check_algorithm(L, 2, "key:sign");
    int scheme = luaL_checkoption(L, 3, NULL, schemes);
    size_t n;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 4, &n);
    int der = lua_toboolean(L, 5);
    psa_algorithm_t alg = signature_alg(scheme, hash, 0);
    uint8_t signature[PSA_SIGNATURE_MAX_SIZE], encoded[PSA_SIGNATURE_MAX_SIZE + 16];
    size_t length;
    psa_key_id_t id;
    psa_status_t status = import_key(key, PSA_KEY_USAGE_SIGN_MESSAGE, alg, &id);
    if (status == PSA_SUCCESS) {
        status = psa_sign_message(id, alg, data, n, signature, sizeof signature, &length);
        psa_destroy_key(id);
    }
    if (status != PSA_SUCCESS)
        return psa_fail(L, "key:sign", status);
    if (scheme == ECDSA && der) {
        size_t der_length;
        if (mbedtls_ecdsa_raw_to_der(key->bits, signature, length, encoded, sizeof encoded, &der_length) != 0)
            return luaL_error(L, "key:sign: cannot encode the signature");
        lua_pushlstring(L, (const char *)encoded, der_length);
        return 1;
    }
    lua_pushlstring(L, (const char *)signature, length);
    return 1;
}

/* key:verify(hash, scheme, data, signature, der) -> boolean (a malformed
 * signature is false) */
static int key_verify(lua_State *L) {
    Key *key = check_key(L, 1);
    psa_algorithm_t hash = check_algorithm(L, 2, "key:verify");
    int scheme = luaL_checkoption(L, 3, NULL, schemes);
    size_t n, nsig;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 4, &n);
    const uint8_t *signature = (const uint8_t *)check_bytes(L, 5, &nsig);
    int der = lua_toboolean(L, 6);
    uint8_t raw[PSA_SIGNATURE_MAX_SIZE];
    if (scheme == ECDSA && der) {
        size_t raw_length;
        if (mbedtls_ecdsa_der_to_raw(key->bits, signature, nsig, raw, sizeof raw, &raw_length) != 0) {
            lua_pushboolean(L, 0);
            return 1;
        }
        signature = raw;
        nsig = raw_length;
    }
    psa_algorithm_t alg = signature_alg(scheme, hash, 1);
    psa_key_id_t id;
    psa_status_t status = import_key(key, PSA_KEY_USAGE_VERIFY_MESSAGE, alg, &id);
    if (status != PSA_SUCCESS)
        return psa_fail(L, "key:verify", status);
    status = psa_verify_message(id, alg, data, n, signature, nsig);
    psa_destroy_key(id);
    lua_pushboolean(L, status == PSA_SUCCESS);
    return 1;
}

/* key:encrypt(data) -> RSA-OAEP (SHA-256) ciphertext */
static int key_encrypt(lua_State *L) {
    Key *key = check_key(L, 1);
    size_t n, length;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 2, &n);
    psa_algorithm_t alg = PSA_ALG_RSA_OAEP(PSA_ALG_SHA_256);
    uint8_t out[PSA_ASYMMETRIC_ENCRYPT_OUTPUT_MAX_SIZE];
    psa_key_id_t id;
    psa_status_t status = import_key(key, PSA_KEY_USAGE_ENCRYPT, alg, &id);
    if (status == PSA_SUCCESS) {
        status = psa_asymmetric_encrypt(id, alg, data, n, NULL, 0, out, sizeof out, &length);
        psa_destroy_key(id);
    }
    if (status == PSA_ERROR_INVALID_ARGUMENT)
        return luaL_error(L, "key:encrypt: the data is too long for the key");
    if (status != PSA_SUCCESS)
        return psa_fail(L, "key:encrypt", status);
    lua_pushlstring(L, (const char *)out, length);
    return 1;
}

/* key:decrypt(data) -> plaintext, or nil (wrong key or tampered data) */
static int key_decrypt(lua_State *L) {
    Key *key = check_key(L, 1);
    size_t n, length;
    const uint8_t *data = (const uint8_t *)check_bytes(L, 2, &n);
    psa_algorithm_t alg = PSA_ALG_RSA_OAEP(PSA_ALG_SHA_256);
    uint8_t out[PSA_ASYMMETRIC_DECRYPT_OUTPUT_MAX_SIZE];
    psa_key_id_t id;
    psa_status_t status = import_key(key, PSA_KEY_USAGE_DECRYPT, alg, &id);
    if (status != PSA_SUCCESS)
        return psa_fail(L, "key:decrypt", status);
    status = psa_asymmetric_decrypt(id, alg, data, n, NULL, 0, out, sizeof out, &length);
    psa_destroy_key(id);
    if (status != PSA_SUCCESS) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushlstring(L, (const char *)out, length);
    mbedtls_platform_zeroize(out, sizeof out);
    return 1;
}

/* key:export(pem, public) -> PEM text or DER bytes (private keys: PKCS#1
 * for RSA, SEC1 for EC; public keys: SubjectPublicKeyInfo) */
static int key_export(lua_State *L) {
    Key *key = check_key(L, 1);
    int pem = lua_toboolean(L, 2), public_only = lua_toboolean(L, 3);
    psa_key_id_t id;
    psa_status_t status = import_key(key, PSA_KEY_USAGE_EXPORT, 0, &id);
    if (status != PSA_SUCCESS)
        return psa_fail(L, "key export", status);
    mbedtls_pk_context pk;
    mbedtls_pk_init(&pk);
    int ret = public_only ? mbedtls_pk_copy_public_from_psa(id, &pk) : mbedtls_pk_copy_from_psa(id, &pk);
    psa_destroy_key(id);
    size_t size = 4 * MAX_KEY;
    uint8_t *buffer = ret == 0 ? (uint8_t *)malloc(size) : NULL;
    int length = -1;
    if (buffer) {
        if (pem) {
            ret = public_only ? mbedtls_pk_write_pubkey_pem(&pk, buffer, size)
                              : mbedtls_pk_write_key_pem(&pk, buffer, size);
            if (ret == 0) {
                length = (int)strlen((const char *)buffer);
                lua_pushlstring(L, (const char *)buffer, (size_t)length);
            }
        } else {
            length = public_only ? mbedtls_pk_write_pubkey_der(&pk, buffer, size)
                                 : mbedtls_pk_write_key_der(&pk, buffer, size);
            if (length > 0) /* written at the end of the buffer */
                lua_pushlstring(L, (const char *)buffer + size - (size_t)length, (size_t)length);
        }
        mbedtls_platform_zeroize(buffer, size);
        free(buffer);
    }
    mbedtls_pk_free(&pk);
    if (length <= 0)
        return luaL_error(L, "key export failed");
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
        {"aead_decrypt", c_aead_decrypt}, {"ed25519_keypair", c_ed25519_keypair}, {"ed25519_sign", c_ed25519_sign},
        {"ed25519_verify", c_ed25519_verify}, {"x25519_public", c_x25519_public}, {"x25519", c_x25519},
        {"base64_encode", c_base64_encode}, {"base64_decode", c_base64_decode}, {"key_generate", c_key_generate},
        {"key_load", c_key_load}, {"argon2id", c_argon2id}, {"bcrypt_check", c_bcrypt_check}, {NULL, NULL},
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
    static const luaL_Reg key_methods[] = {
        {"info", key_info},       {"public", key_public},   {"sign", key_sign},     {"verify", key_verify},
        {"encrypt", key_encrypt}, {"decrypt", key_decrypt}, {"export", key_export}, {NULL, NULL},
    };
    luaL_newmetatable(L, KEY_META);
    lua_pushcfunction(L, key_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, key_methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
