/*
 *  _________________________________
 * / luna/src/backend/luna_backend.h \
 * |                                 |
 * | Compiler backend C API          |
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

#ifndef LUNA_BACKEND_H
#define LUNA_BACKEND_H

/* C API of Luna's backend (see internals/compiler.md, "Backend C API").
 *
 * The only boundary between the frontend (C/Lua) and Clang/LLVM/LLD (C++).
 * Everything is argv-style arguments: any Clang or LLD flag works without
 * changing the ABI. Diagnostics go to stderr. */

#ifdef __cplusplus
extern "C" {
#endif

#define LUNA_BACKEND_API_VERSION 1u

unsigned luna_backend_api_version(void);

/* Dispatches a luna invocation if it belongs to the compiler or to a tool:
 * the `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm`, `readelf`
 * subcommands, internal jobs (`-cc1`, `-cc1as`, `ld.lld`) or the binary
 * invoked under one of those names or clang/clang++ (symlinks). Sets
 * *handled to 0 otherwise. */
int luna_backend_main(int argc, const char *const *argv, int *handled);

/* Install prefix: the first directory, from the executable's up to three
 * levels above it, that contains lib/luna. It is the same search the driver
 * uses to find the target bundles. */
const char *luna_backend_prefix(void);

/* Full Clang driver. argv[0] is the mode: "cc" or "c++". Runs each job by
 * re-launching the executable itself (`luna -cc1 ...`, `luna ld.lld ...`). */
int luna_cc(int argc, const char *const *argv);

/* A job of Clang's frontend. argv[0] is "-cc1" or "-cc1as". */
int luna_cc1(int argc, const char *const *argv);

/* Embedded LLD. argv[0] picks the format, as in lld: "ld.lld" (ELF). */
int luna_link(int argc, const char *const *argv);

#ifdef __cplusplus
}
#endif

#endif
