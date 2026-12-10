/*
 *  _________________________________________
 * / luna/tests/build/fixtures/stdperos/part \
 * | _darwin.c                               |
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

#ifndef __APPLE__
#error "part_darwin.c is compiled for macOS only"
#endif

int stdperos_system(void) {
    return 2;
}
