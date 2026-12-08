-- What the backend is made of (internals/specs/release-pipeline.md, phase 2), kept as
-- data the way scripts/lib/luals_units.lua keeps LuaLS's: LLD's source lists
-- (lld/Common/CMakeLists.txt and lld/ELF/CMakeLists.txt of the pinned LLVM), the
-- LLVM tools luna compiles unchanged, and the files each of them generates with
-- llvm-tblgen. Paths are relative to the LLVM source tree, except `glue`, which is
-- the repository's.

local units = {}

-- lldCommon: lld/Common/*.cpp
units.lld_common = {
  "Args", "CommonLinkerContext", "DriverDispatcher", "DWARF", "ErrorHandler", "Filesystem", "Memory",
  "Reproduce", "Strings", "TargetOptionsCommandFlags", "Timer", "Utils", "Version",
}

-- lldELF: lld/ELF/*.cpp (the architectures' files are in Arch/)
units.lld_elf = {
  "AArch64ErrataFix", "Arch/AArch64", "Arch/AMDGPU", "Arch/ARM", "Arch/AVR", "Arch/Hexagon", "Arch/LoongArch",
  "Arch/Mips", "Arch/MipsArchTree", "Arch/MSP430", "Arch/PPC", "Arch/PPC64", "Arch/RISCV", "Arch/SPARCV9",
  "Arch/SystemZ", "Arch/X86", "Arch/X86_64", "ARMErrataFix", "BPSectionOrderer", "CallGraphSort", "DWARF",
  "Driver", "DriverUtils", "EhFrame", "ICF", "InputFiles", "InputSection", "LTO", "LinkerScript", "MapFile",
  "MarkLive", "OutputSections", "Relocations", "ScriptLexer", "ScriptParser", "SymbolTable", "Symbols",
  "SyntheticSections", "Target", "Thunks", "Writer",
}

-- lldCOFF, lldMinGW and lldMachO: the drivers for Windows and macOS (internals/specs/release-pipeline.md, phase 3b)
units.lld_coff = {
  "CallGraphSort", "Chunks", "COFFLinkerContext", "DebugTypes", "DLL", "Driver", "DriverUtils", "ICF", "InputFiles",
  "LLDMapFile", "LTO", "MapFile", "MarkLive", "MinGW", "PDB", "SymbolTable", "Symbols", "Writer",
}
units.lld_mingw = { "Driver" }
units.lld_macho = {
  "Arch/ARM64", "Arch/ARM64Common", "Arch/ARM64_32", "Arch/X86_64", "ConcatOutputSection", "Driver", "DriverUtils",
  "Dwarf", "EhFrame", "ExportTrie", "ICF", "InputFiles", "InputSection", "LinkerOptimizationHints", "LTO", "MapFile",
  "MarkLive", "ObjC", "OutputSection", "OutputSegment", "Relocations", "BPSectionOrderer", "SectionPriorities",
  "Sections", "SymbolTable", "Symbols", "SyntheticSections", "Target", "UnwindInfoSection", "Writer",
}

-- Clang's cc1 and cc1as, and the LLVM tools of `luna ar`, `objcopy`, `strip`, `nm`, `readelf`: their sources
-- are compiled unchanged. `tablegen` lists the .td files whose -gen-opt-parser-defs output (`<name>.inc`) the
-- sources include; `files` are the .cpp files, in the tool's directory.
units.tools = {
  { dir = "clang/tools/driver", files = { "cc1_main", "cc1as_main" } },
  { dir = "llvm/tools/llvm-ar", files = { "llvm-ar" } },
  {
    dir = "llvm/tools/llvm-objcopy",
    files = { "ObjcopyOptions", "llvm-objcopy" },
    tablegen = { "ObjcopyOpts", "BitcodeStripOpts", "InstallNameToolOpts", "StripOpts" },
  },
  { dir = "llvm/tools/llvm-nm", files = { "llvm-nm" }, tablegen = { "Opts" } },
  {
    dir = "llvm/tools/llvm-readobj",
    files = {
      "ARMWinEHPrinter", "COFFDumper", "COFFImportDumper", "ELFDumper", "MachODumper", "ObjDumper", "WasmDumper",
      "Win64EHDumper", "WindowsResourceDumper", "XCOFFDumper", "llvm-readobj",
    },
    tablegen = { "Opts" },
  },
}

-- The part of llvm-tblgen that writes option parsers (what luna needs): the sources of
-- llvm/utils/TableGen, linked with the LLVM libraries of the build machine.
units.tblgen = { "llvm-min-tblgen", "Basic/TableGen", "OptionParserEmitter", "Common/OptEmitter" }
units.tblgen_libs = { "LLVMTableGen", "LLVMSupport", "LLVMDemangle", "LLVMTargetParser" }

-- What of the LLVM monorepo is extracted (the archive has no use for the rest: 160 000 files).
units.source_prefixes = {
  "lld/", "llvm/utils/TableGen/", "llvm/tools/llvm-ar/", "llvm/tools/llvm-nm/", "llvm/tools/llvm-objcopy/",
  "llvm/tools/llvm-readobj/", "clang/tools/driver/", "libunwind/include/", "compiler-rt/lib/builtins/",
}

-- What of the monorepo the backend made from sources needs (the targets Alpine has no packages for): the includes and
-- libraries of LLVM and Clang, their generators, libc++ and libc++abi for the macOS bundle and the shared headers of
-- llvm-libc that libc++ includes. Other targets' code generators are left out: luna builds X86, AArch64 and RISCV.
units.full_prefixes = {
  "lld/", "llvm/include/", "llvm/lib/", "llvm/utils/TableGen/", "llvm/tools/llvm-ar/", "llvm/tools/llvm-nm/",
  "llvm/tools/llvm-objcopy/", "llvm/tools/llvm-readobj/", "clang/include/", "clang/lib/", "clang/tools/driver/",
  "clang/utils/TableGen/", "libcxx/include/", "libcxx/src/", "libcxx/vendor/", "libcxxabi/include/", "libcxxabi/src/",
  "libunwind/include/", "libunwind/src/", "compiler-rt/lib/builtins/", "libc/shared/", "libc/src/__support/", "libc/hdr/",
  "libc/include/", "libc/config/", "third-party/siphash/",
}
-- (the targets whose directories under llvm/lib/Target are kept: the ones built, and ARM, whose .td file the
-- target parser's tables read)
units.full_targets = { X86 = true, AArch64 = true, RISCV = true, ARM = true, PowerPC = true }

---Is `name` (a path of the monorepo, the archive's own prefix removed) part of the full extraction?
---@param name string
---@return boolean
function units.full_keep(name)
  local target = name:match("^llvm/lib/Target/([^/]+)/")
  if target and not units.full_targets[target] then return false end
  if name:find("^clang/lib/Headers/") then return false end
  for _, prefix in ipairs(units.full_prefixes) do
    if name:sub(1, #prefix) == prefix then return true end
  end
  return false
end

-- The Alpine packages a backend is built from, per architecture (their versions and hashes are in
-- scripts/backend.lock).
units.packages = {
  "llvm22-dev", "llvm22-static", "clang22-dev", "clang22-static", "clang22-headers", "libstdc++-dev", "zlib-dev",
  "zlib-static", "zstd-dev", "zstd-static",
}

return units
