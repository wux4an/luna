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

#include "lua.h"

/* Runs a script in a Lua state of its own, as `luna run` does: argv[0] is
 * the script, the rest its arguments. Returns the exit status. */
int luna_cmd_run_script(int argc, const char **argv);

/* Adds run_script to the table on top of the stack (luna.cmd.native). */
void luna_cmd_run_register(lua_State *L);

#endif
