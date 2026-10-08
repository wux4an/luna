/*
 *  ________________________________
 * / luna/src/std/async/thread.h    \
 * |                                |
 * | async.thread's core: interface |
 * |                                |
 * | License: MPL 2.0               |
 * |                                |
 * \ Copyright (c) 2026 wux4an      /
 *  --------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_ASYNC_THREAD_H
#define LUNA_STD_ASYNC_THREAD_H

#include "lua.h"

/* async.thread's core (thread.c): registers the handle type and adds
 * thread_start to the module table on top of the stack. */
void luna_std_async_thread_register(lua_State *L);

#endif
