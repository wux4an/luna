/*
 *  _________________________________________
 * / luna/tests/build/fixtures/stdperos/part \
 * | .h                                      |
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

#ifndef STDPEROS_PART_H
#define STDPEROS_PART_H

/* What the per-system files of this fixture module define: part_linux.c, part_darwin.c, part_windows.c and
 * part_posix.c each guard themselves with #error, so a build that selects a file for the wrong system fails. */
int stdperos_system(void);
int stdperos_posix(void);

#endif
