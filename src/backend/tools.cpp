/*
 *  _________________________________
 * / luna/src/backend/tools.cpp      \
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

#include "tools.h"

#include "llvm/ADT/SmallVector.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/LLVMDriver.h"

int llvm_ar_main(int argc, char **argv, const llvm::ToolContext &);
int llvm_objcopy_main(int argc, char **argv, const llvm::ToolContext &);
int llvm_nm_main(int argc, char **argv, const llvm::ToolContext &);
int llvm_readobj_main(int argc, char **argv, const llvm::ToolContext &);

namespace {

struct Tool {
    const char *name;
    int (*main)(int, char **, const llvm::ToolContext &);
};

/* Several tools share a main: LLVM's picks the mode from argv[0]. */
constexpr Tool kTools[] = {
    {"ar", llvm_ar_main},
    {"ranlib", llvm_ar_main},
    {"dlltool", llvm_ar_main},
    {"objcopy", llvm_objcopy_main},
    {"strip", llvm_objcopy_main},
    {"nm", llvm_nm_main},
    {"readelf", llvm_readobj_main},
};

const Tool *find_tool(llvm::StringRef name) {
    for (const Tool &tool : kTools) {
        if (name == tool.name)
            return &tool;
    }
    return nullptr;
}

} // namespace

bool luna_is_tool(llvm::StringRef name) { return find_tool(name) != nullptr; }

int luna_run_tool(int argc, const char *const *argv) {
    const Tool *tool = find_tool(argv[0]);
    if (!tool)
        return 1;
    const char **init_argv = const_cast<const char **>(argv);
    // (InitLLVM takes both by reference and, on Windows, replaces them with the process's whole command line: a copy of
    // the count keeps `argc` the length of `argv`)
    int init_argc = argc;
    llvm::InitLLVM init(init_argc, init_argv);

    /* LLVM's tools take char **; they do not modify it. */
    llvm::SmallVector<char *, 64> args;
    for (int i = 0; i < argc; ++i)
        args.push_back(const_cast<char *>(argv[i]));
    args.push_back(nullptr);

    llvm::ToolContext context;
    context.Path = argv[0];
    context.PrependArg = nullptr;
    context.NeedsPrependArg = false;
    return tool->main(argc, args.data(), context);
}
