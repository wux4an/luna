/*
 *  ___________________________
 * / luna/src/cmd/build/build.h  \
 * |                           |
 * | luna build command        |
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

#ifndef LUNA_CMD_BUILD_H
#define LUNA_CMD_BUILD_H

/* `luna build <input.lua> [options]`. argv[0] is "build"; the rest are
 * the command's arguments (see docs/specs/luna-build.md). */
int cmd_build(int argc, const char **argv);

#endif
