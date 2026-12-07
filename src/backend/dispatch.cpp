/*
 *  _______________________________
 * / luna/src/backend/dispatch.cpp \
 * |                               |
 * | Compiler invocation dispatch  |
 * |                               |
 * | License: MPL 2.0              |
 * |                               |
 * \ Copyright (c) 2026 wux4an     /
 *  -------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

// Common entry point of the backend: decides whether a luna invocation
// belongs to the compiler (by subcommand or by executable name) and runs it.
#include "luna_backend.h"
#include "tools.h"

#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Path.h"

#include <string>

namespace {

// Driver mode from the name the binary was invoked with, as Clang does:
// clang, clang++, x86_64-linux-musl-clang++, cc, c++, luna-c++...
const char *mode_from_program_name(llvm::StringRef name) {
    if (name.ends_with("clang++") || name == "c++" || name.ends_with("-c++"))
        return "c++";
    if (name.ends_with("clang") || name == "cc" || name.ends_with("-cc"))
        return "cc";
    return nullptr;
}

int run_with_mode(const char *mode, int argc, const char *const *argv) {
    llvm::SmallVector<const char *, 64> args = {mode};
    args.append(argv + 1, argv + argc);
    return luna_cc(static_cast<int>(args.size()), args.data());
}

// Invoked through a symlink (`ar`, `/usr/local/bin/ranlib`...): the tool
// gets its name without the path as argv[0].
int run_tool_named(llvm::StringRef name, int argc, const char *const *argv) {
    std::string tool = name.str();
    llvm::SmallVector<const char *, 64> args = {tool.c_str()};
    args.append(argv + 1, argv + argc);
    return luna_run_tool(static_cast<int>(args.size()), args.data());
}

} // namespace

extern "C" int luna_backend_main(int argc, const char *const *argv, int *handled) {
    *handled = 1;
    llvm::StringRef program = llvm::sys::path::filename(argv[0]);
    if (const char *mode = mode_from_program_name(program))
        return run_with_mode(mode, argc, argv);
    if (program == "ld.lld" || program == "ld64.lld" || program == "lld-link")
        return luna_link(argc, argv);
    if (luna_is_tool(program))
        return run_tool_named(program, argc, argv);

    llvm::StringRef command = argc > 1 ? argv[1] : "";
    if (command == "cc" || command == "c++")
        return luna_cc(argc - 1, argv + 1);
    if (luna_is_tool(command))
        return luna_run_tool(argc - 1, argv + 1);
    if (command == "-cc1" || command == "-cc1as")
        return luna_cc1(argc - 1, argv + 1);
    if (command == "ld.lld" || command == "ld64.lld" || command == "lld-link")
        return luna_link(argc - 1, argv + 1);

    *handled = 0;
    return 0;
}
