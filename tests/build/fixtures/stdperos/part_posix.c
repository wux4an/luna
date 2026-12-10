/*
 *  _________________________________________
 * / luna/tests/build/fixtures/stdperos/part \
 * | _posix.c                                |
 * |                                         |
 * | fixture: a module with per-system files |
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

#include "part.h"

#ifdef _WIN32
#error "part_posix.c is compiled for Linux and macOS only"
#endif

int stdperos_posix(void) {
    return 4;
}
