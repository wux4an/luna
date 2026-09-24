/*
 *  _________________________________
 * / luna/src/backend/tools.h        \
 * |                                 |
 * | Drop-in tools (ar, ranlib, ...) |
 * |                                 |
 * | License: MPL 2.0                |
 * |                                 |
 * \ Copyright (c) 2026 wux4an       /
 *  ---------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_BACKEND_TOOLS_H
#define LUNA_BACKEND_TOOLS_H

#include "llvm/ADT/StringRef.h"

/* Drop-in tools (ar, ranlib, ...): LLVM's, compiled from gen 0's LLVM
 * clone, internal to the backend. */
bool luna_is_tool(llvm::StringRef name);

/* argv[0] is the tool name ("ar", "ranlib", ...): the LLVM tool picks its
 * mode from that name. */
int luna_run_tool(int argc, const char *const *argv);

#endif
