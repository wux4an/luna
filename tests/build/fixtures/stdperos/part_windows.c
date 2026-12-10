/*
 *  _________________________________________
 * / luna/tests/build/fixtures/stdperos/part \
 * | _windows.c                              |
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

#ifndef _WIN32
#error "part_windows.c is compiled for Windows only"
#endif

int stdperos_system(void) {
    return 3;
}

int stdperos_posix(void) {
    return 0;
}
