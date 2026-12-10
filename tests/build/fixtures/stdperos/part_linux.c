/*
 *  _________________________________________
 * / luna/tests/build/fixtures/stdperos/part \
 * | _linux.c                                |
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

#ifndef __linux__
#error "part_linux.c is compiled for Linux only"
#endif

int stdperos_system(void) {
    return 1;
}
