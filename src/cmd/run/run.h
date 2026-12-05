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

#include <stddef.h>

/* Runs a script in a Lua state of its own, as `luna run` does: argv[0] is
 * the script, the rest its arguments. Returns the exit status. */
int luna_cmd_run_script(int argc, const char **argv);

/* Runs code that is not in a file (`luna -e <code>`, `luna -`) like `luna run <file>` does: the same
 * runtime, arguments, traceback, exit status and reporter. argv[0] is the flag (`-e` or `-`, what
 * `arg[0]` holds), the rest the program's arguments; `chunkname` is the code's (`=(command line)`,
 * `=stdin`). Modules are looked up from the current directory (and the project's root, dependencies
 * included). A first line starting with `#` is skipped when `skip_shebang` is set. */
int luna_cmd_run_inline(const char *chunkname, const char *code, size_t size, int skip_shebang, int argc,
                        const char **argv);

/* Adds run_script to the table on top of the stack (luna.cmd.native). */
void luna_cmd_run_register(lua_State *L);

#endif
