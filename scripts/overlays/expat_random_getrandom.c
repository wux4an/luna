/*
 *  _________________________________________
 * / luna/scripts/overlays/                  \
 * | expat_random_getrandom.c                |
 * |                                         |
 * | expat's getrandom reader, only where    |
 * | the system has getrandom                |
 * |                                         |
 * | License: MPL 2.0                        |
 * |                                         |
 * \ Copyright (c) 2026 wux4an               /
 *  -----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

/* scripts/deps.lock installs expat's readers of random bytes (random_getrandom.c as random_getrandom_linux.c,
 * random_arc4random_buf.c, random_rand_s.c) in included/: each exists only where its system call does (getrandom on
 * Linux, arc4random_buf on macOS, rand_s on Windows) and expat_config.h says which one is in use. This file is the
 * one that is compiled, and takes in the right one. */
#include "expat_config.h"

#if defined(HAVE_GETRANDOM) || defined(HAVE_SYSCALL_GETRANDOM)
#include "random_getrandom_linux.c"
#elif defined(HAVE_ARC4RANDOM_BUF)
#include "random_arc4random_buf.c"
#elif defined(_WIN32)
#include "random_rand_s.c"
#endif
