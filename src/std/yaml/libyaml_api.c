/*
 *  _________________________________________
 * / luna/src/std/yaml/libyaml_api.c         \
 * |                                         |
 * | libyaml's api.c with its version macros |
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

#define YAML_VERSION_MAJOR 0
#define YAML_VERSION_MINOR 2
#define YAML_VERSION_PATCH 5
#define YAML_VERSION_STRING "0.2.5"

/* libyaml's src/api.c (installed as api.inc by scripts/deps.lock): it
 * reads the version macros that its configure script writes in config.h.
 * Keep them equal to the version pinned in scripts/deps.lock. */
#include "api.inc"
