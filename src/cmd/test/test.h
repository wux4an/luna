/*
 *  ___________________________
 * / luna/src/cmd/test/test.h   \
 * |                           |
 * | luna test command         |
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

#ifndef LUNA_CMD_TEST_H
#define LUNA_CMD_TEST_H

/* `luna test [paths...] [options]`. argv[0] is "test"; the rest are the
 * command's arguments (see docs/specs/luna-test.md). */
int cmd_test(int argc, const char **argv);

#endif
