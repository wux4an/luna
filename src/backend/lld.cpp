/*
 *  ___________________________
 * / luna/src/backend/lld.cpp  \
 * |                           |
 * | Embedded LLD linker       |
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

// Embedded LLD: `luna ld.lld ...`. lldMain picks the format from argv[0].
#include "luna_backend.h"

#include "lld/Common/Driver.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/raw_ostream.h"

// COFF/Mach-O/Wasm are added here when those targets exist.
LLD_HAS_DRIVER(elf)

extern "C" int luna_link(int argc, const char *const *argv) {
    const char **init_argv = const_cast<const char **>(argv);
    llvm::InitLLVM init(argc, init_argv);

    llvm::ArrayRef<const char *> args(argv, argc);
    lld::Result result = lld::lldMain(args, llvm::outs(), llvm::errs(),
                                      {{lld::Gnu, &lld::elf::link}});
    return result.retCode;
}
