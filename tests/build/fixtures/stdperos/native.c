/*
 *  _________________________________________
 * / luna/tests/build/fixtures/stdperos/nati \
 * | ve.c                                    |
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

/* The portable layer: it needs both per-system parts to link, so a target that selects too few fails to link. */
int stdperos_total(void) {
    return stdperos_system() + stdperos_posix();
}
