/*
 *  ___________________________
 * / luna/src/core/sha256.h    \
 * |                           |
 * | SHA-256 for cache keys    |
 * |                           |
 * | License: MPL 2.0          |
 * |                           |
 * \ Copyright (c) 2026 wux4an /
 *  ---------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_CORE_SHA256_H
#define LUNA_CORE_SHA256_H

#include <stddef.h>

/* SHA-256 (FIPS 180-4) of a memory block. For cache keys, not for
 * security. */
void luna_sha256(const void *data, size_t size, unsigned char digest[32]);

#endif
