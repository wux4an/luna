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

// Embedded LLD: `luna ld.lld ...` (ELF, and MinGW when `-m i386pep` and kin ask for it), `luna ld64.lld ...`
// (Mach-O) and `luna lld-link ...` (COFF). lldMain picks the format from argv[0].
#include "luna_backend.h"

#include "lld/Common/Driver.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/raw_ostream.h"

// Wasm is added here when that target exists.
LLD_HAS_DRIVER(elf)
LLD_HAS_DRIVER(coff)
LLD_HAS_DRIVER(mingw)
LLD_HAS_DRIVER(macho)

extern "C" int luna_link(int argc, const char *const *argv) {
    const char **init_argv = const_cast<const char **>(argv);
    // (InitLLVM takes both by reference and, on Windows, replaces them with the process's whole command line: a copy of
    // the count keeps `argc` the length of `argv`)
    int init_argc = argc;
    llvm::InitLLVM init(init_argc, init_argv);

    llvm::ArrayRef<const char *> args(argv, argc);
    lld::Result result = lld::lldMain(args, llvm::outs(), llvm::errs(),
                                      {{lld::Gnu, &lld::elf::link},
                                       {lld::WinLink, &lld::coff::link},
                                       {lld::MinGW, &lld::mingw::link},
                                       {lld::Darwin, &lld::macho::link}});
    return result.retCode;
}
