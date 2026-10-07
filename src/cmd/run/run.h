/*
 *  ___________________________
 * / luna/src/cmd/run/run.h    \
 * |                           |
 * | luna run command          |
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

#ifndef LUNA_CMD_RUN_H
#define LUNA_CMD_RUN_H

/* `luna run <script.lua> [arguments]`. argv[0] is the script. */
int cmd_run(int argc, const char **argv);

#endif
