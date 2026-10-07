/*
 *  ___________________________
 * / luna/src/cmd/init/init.h   \
 * |                           |
 * | luna init command         |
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

#ifndef LUNA_CMD_INIT_H
#define LUNA_CMD_INIT_H

/* `luna init [dir] [options]`. argv[0] is "init"; the rest are the
 * command's arguments (see docs/specs/luna-init.md). */
int cmd_init(int argc, const char **argv);

#endif
