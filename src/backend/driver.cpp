/*
 *  ___________________________________
 * / luna/src/backend/driver.cpp       \
 * |                                   |
 * | Clang driver and cc1 entry points |
 * |                                   |
 * | License: MPL 2.0                  |
 * |                                   |
 * \ Copyright (c) 2026 wux4an         /
 *  -----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

// Clang driver inside luna (`luna cc`, `luna c++`) and entry point of the
// -cc1/-cc1as jobs. It follows clang_main (clang/tools/driver/driver.cpp)
// with three differences:
//   - the defaults come from the target bundle (lib/luna/targets/<triple>/luna.cfg);
//   - each -cc1 job re-executes this same binary (there is no in-process CC1Main);
//   - the link job is redirected to `luna ld.lld` (embedded LLD).
#include "luna_backend.h"

#include "clang/Basic/Diagnostic.h"
#include "clang/Basic/DiagnosticIDs.h"
#include "clang/Basic/DiagnosticOptions.h"
#include "clang/Driver/Compilation.h"
#include "clang/Driver/Driver.h"
#include "clang/Driver/Job.h"
#include "clang/Driver/SanitizerArgs.h"
#include "clang/Driver/Tool.h"
#include "clang/Driver/ToolChain.h"
#include "clang/Frontend/CompilerInvocation.h"
#include "clang/Frontend/TextDiagnosticPrinter.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Allocator.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/TargetSelect.h"
#include "llvm/Support/VirtualFileSystem.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/TargetParser/Triple.h"

#include <cstdint>
#include <memory>
#include <string>

int cc1_main(llvm::ArrayRef<const char *> Argv, const char *Argv0, void *MainAddr);
int cc1as_main(llvm::ArrayRef<const char *> Argv, const char *Argv0, void *MainAddr);

namespace {

// The machine luna itself runs on (a luna cross-compiled for arm64 or rv64 compiles for its own machine).
#if defined(_WIN32)
constexpr const char *kDefaultTarget = "x86_64-unknown-windows-gnu";
#elif defined(__APPLE__) && defined(__aarch64__)
constexpr const char *kDefaultTarget = "aarch64-apple-darwin";
#elif defined(__APPLE__)
constexpr const char *kDefaultTarget = "x86_64-apple-darwin";
#elif defined(__aarch64__)
constexpr const char *kDefaultTarget = "aarch64-linux-musl";
#elif defined(__riscv) && __riscv_xlen == 64
constexpr const char *kDefaultTarget = "riscv64-linux-musl";
#else
constexpr const char *kDefaultTarget = "x86_64-linux-musl";
#endif

std::string self_path() {
    return llvm::sys::fs::getMainExecutable(nullptr, (void *)(intptr_t)&self_path);
}

// Last --target=<t> / -target <t> / --target <t>, as Clang does.
std::string requested_target(llvm::ArrayRef<const char *> args) {
    std::string target = kDefaultTarget;
    for (size_t i = 0; i < args.size(); ++i) {
        if (!args[i]) continue;
        llvm::StringRef arg(args[i]);
        if (arg.consume_front("--target="))
            target = arg.str();
        else if ((arg == "-target" || arg == "--target") && i + 1 < args.size())
            target = args[++i];
    }
    return target;
}

// Install prefix: the first directory, from the executable's up to three
// levels above it, that contains lib/luna (the way Zig finds its lib/). So a
// luna in build/gen0/ or build/bootstrap/genN/ uses the project's lib/
// without symlinks.
std::string install_prefix(llvm::StringRef self) {
    llvm::StringRef dir = llvm::sys::path::parent_path(self);
    for (int level = 0; level < 4 && !dir.empty(); ++level) {
        llvm::SmallString<256> probe(dir);
        llvm::sys::path::append(probe, "lib", "luna");
        if (llvm::sys::fs::is_directory(probe))
            return dir.str();
        dir = llvm::sys::path::parent_path(dir);
    }
    return llvm::sys::path::parent_path(self).str();
}

// compiler-rt runtimes that need the dynamic loader or intercept functions
// with dlsym: in a static binary they fail to link (_DYNAMIC) or produce a
// broken binary (realtime crashes, fuzzer loses sigaction). Returns the
// option that asked for one, or nullptr. It uses the same SanitizerArgs that
// decide which runtime to link, so -fno-sanitize=... is honored.
const char *static_unsupported_sanitizer(const clang::driver::SanitizerArgs &sanitizers) {
    if (sanitizers.needsAsanRt()) return "-fsanitize=address";
    if (sanitizers.needsHwasanRt()) return "-fsanitize=hwaddress";
    if (sanitizers.needsTsanRt()) return "-fsanitize=thread";
    if (sanitizers.needsMsanRt()) return "-fsanitize=memory";
    if (sanitizers.needsLsanRt()) return "-fsanitize=leak";
    if (sanitizers.needsDfsanRt()) return "-fsanitize=dataflow";
    if (sanitizers.needsTysanRt()) return "-fsanitize=type";
    if (sanitizers.needsRtsanRt()) return "-fsanitize=realtime";
    if (sanitizers.needsFuzzer()) return "-fsanitize=fuzzer";
    if (sanitizers.needsMemProfRt()) return "-fmemory-profile";
    return nullptr;
}

bool expand_response_files(llvm::SmallVectorImpl<const char *> &args,
                           llvm::BumpPtrAllocator &alloc, llvm::vfs::FileSystem &vfs) {
    llvm::cl::ExpansionContext ctx(alloc, llvm::cl::TokenizeGNUCommandLine, &vfs);
    if (llvm::Error err = ctx.expandResponseFiles(args)) {
        llvm::errs() << "luna: " << llvm::toString(std::move(err)) << '\n';
        return false;
    }
    return true;
}

} // namespace

extern "C" unsigned luna_backend_api_version(void) { return LUNA_BACKEND_API_VERSION; }

extern "C" const char *luna_backend_prefix(void) {
    static const std::string prefix = install_prefix(self_path());
    return prefix.c_str();
}

extern "C" int luna_cc(int argc, const char *const *argv) {
    const char **init_argv = const_cast<const char **>(argv);
    // (InitLLVM takes both by reference and, on Windows, replaces them with the process's whole command line: a copy of
    // the count keeps `argc` the length of `argv`)
    int init_argc = argc;
    llvm::InitLLVM init(init_argc, init_argv);
    llvm::InitializeAllTargets();

    const std::string self = self_path();
    const bool cxx = llvm::StringRef(argv[0]) == "c++";
    auto vfs = llvm::vfs::getRealFileSystem();
    llvm::BumpPtrAllocator alloc;

    llvm::SmallVector<const char *, 64> user(argv + 1, argv + argc);
    if (!expand_response_files(user, alloc, *vfs))
        return 1;

    const std::string triple = llvm::Triple::normalize(requested_target(user));
    llvm::SmallString<256> cfg(install_prefix(self));
    llvm::sys::path::append(cfg, "lib", "luna", "targets");
    llvm::sys::path::append(cfg, triple, "luna.cfg");
    if (!llvm::sys::fs::exists(cfg)) {
        llvm::errs() << "luna: target not installed: " << triple << " (missing " << cfg << ")\n";
        return 1;
    }

    // The defaults go in the config, not in argv: that way they do not produce
    // "argument unused" when compiling with -c.
    const std::string target_arg = "--target=" + triple;
    const std::string config_arg = "--config=" + cfg.str().str();
    // The linker the link job names: this binary. Given here, after the config file's own line (which says
    // /proc/self/exe, a path macOS and Windows do not have), because the last --ld-path wins.
#if defined(__APPLE__) || defined(_WIN32)
    const std::string ld_path_arg = "--ld-path=" + self;
#endif
    llvm::SmallVector<const char *, 64> args = {
        self.c_str(),
        cxx ? "--driver-mode=g++" : "--driver-mode=gcc",
        "--no-default-config",
        config_arg.c_str(),
#if defined(__APPLE__) || defined(_WIN32)
        ld_path_arg.c_str(),
        "-Qunused-arguments", // (--ld-path is not used by a compile)
#endif
        target_arg.c_str(),
    };
    args.append(user.begin(), user.end());

    std::unique_ptr<clang::DiagnosticOptions> diag_opts = clang::CreateAndPopulateDiagOpts(args);
    auto *diag_client = new clang::TextDiagnosticPrinter(llvm::errs(), *diag_opts);
    diag_client->setPrefix("luna");
    clang::DiagnosticsEngine diags(clang::DiagnosticIDs::create(), *diag_opts, diag_client);
    clang::ProcessWarningOptions(diags, *diag_opts, *vfs, /*ReportDiags=*/false);

    // No CC1Main: the driver runs `<self> -cc1 ...` as a separate process,
    // which isolates crashes and LLVM's global state between files.
    clang::driver::Driver driver(self, triple, diags, "luna", vfs);
    std::unique_ptr<clang::driver::Compilation> compilation(driver.BuildCompilation(args));
    if (!compilation || compilation->containsError())
        return 1;

    // Only relevant when linking: with -c, instrumented objects compile
    // normally.
    bool links = false;
    for (const clang::driver::Command &job : compilation->getJobs())
        links = links || job.getCreator().isLinkJob();
    if (links) {
        const clang::driver::SanitizerArgs sanitizers =
            compilation->getDefaultToolChain().getSanitizerArgs(compilation->getArgs());
        if (const char *flag = static_unsupported_sanitizer(sanitizers)) {
            llvm::errs() << "luna: error: " << flag << " is not supported in static binaries: "
                         << "its runtime needs the dynamic loader. Static binaries support "
                         << "-fsanitize=undefined, safe-stack, numerical, cfi, kcfi, "
                         << "function and shadow-call-stack, --coverage and -fprofile-instr-generate.\n";
            return 1;
        }
    }

    // The link job points to --ld-path (this binary, see luna.cfg); the linker's name
    // is prepended so that main.c dispatches it to LLD, whose flavor it picks: "ld.lld"
    // (ELF, and MinGW by its `-m`), "ld64.lld" (Mach-O) or "lld-link" (COFF).
    const llvm::Triple link_triple(triple);
    const char *linker = "ld.lld";
    if (link_triple.isOSDarwin())
        linker = "ld64.lld";
    else if (link_triple.isOSWindows() && link_triple.isWindowsMSVCEnvironment())
        linker = "lld-link";
    for (clang::driver::Command &job : compilation->getJobs()) {
        if (!job.getCreator().isLinkJob())
            continue;
        llvm::opt::ArgStringList link_args;
        link_args.push_back(linker);
        link_args.append(job.getArguments().begin(), job.getArguments().end());
        job.replaceExecutable(compilation->getArgs().MakeArgString(self));
        job.replaceArguments(link_args);
    }

    llvm::SmallVector<std::pair<int, const clang::driver::Command *>, 4> failing;
    int result = driver.ExecuteCompilation(*compilation, failing);
    for (const auto &[code, command] : failing) {
        if (!result)
            result = code;
        if (code < 0 || code == 70 || code > 128) {
            driver.generateCompilationDiagnostics(*compilation, *command);
            break;
        }
    }
    diags.getClient()->finish();
    return result;
}

extern "C" int luna_cc1(int argc, const char *const *argv) {
    const char **init_argv = const_cast<const char **>(argv);
    // (InitLLVM takes both by reference and, on Windows, replaces them with the process's whole command line: a copy of
    // the count keeps `argc` the length of `argv`)
    int init_argc = argc;
    llvm::InitLLVM init(init_argc, init_argv);

    // Same as ExecuteCC1Tool in clang: [program, -cc1|-cc1as, ...].
    const std::string self = self_path();
    llvm::SmallVector<const char *, 256> args = {self.c_str()};
    args.append(argv, argv + argc);

    auto vfs = llvm::vfs::getRealFileSystem();
    llvm::BumpPtrAllocator alloc;
    if (!expand_response_files(args, alloc, *vfs))
        return 1;

    void *main_addr = (void *)(intptr_t)&self_path;
    llvm::StringRef tool(args[1]);
    if (tool == "-cc1")
        return cc1_main(llvm::ArrayRef(args).slice(1), args[0], main_addr);
    if (tool == "-cc1as")
        return cc1as_main(llvm::ArrayRef(args).slice(2), args[0], main_addr);
    llvm::errs() << "luna: unknown internal tool: " << tool << '\n';
    return 1;
}
