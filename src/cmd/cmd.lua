-- luna's command line (docs/specs/luna-cli.md): an @std.cli app made of the
-- commands in src/cmd/<command>/. main.c runs it for everything but the
-- backend's tools and `luna run <file>`.
local cli = require("@std.cli")
local native = require("luna.cmd.native")

local app = cli.app("luna", "A Lua 5.1 runtime and toolchain in one static binary.", {
    version = ("%s (backend API %d)"):format(native.version, native.backend_api),
})

app:add(require("luna.cmd.run"), require("luna.cmd.build"), require("luna.cmd.test"), require("luna.cmd.init"))

app:command("version", "Show the version (also -V, --version)", function(ctx)
    ctx:print("luna %s (backend API %d)", native.version, native.backend_api)
end)

-- The drop-in tools: the backend runs them before the command line starts
-- (src/backend/dispatch.cpp, tools.cpp); they are here for the help and
-- for shell completion.
local TOOLS = {
    {"cc", "C compiler (full Clang driver)"},
    {"c++", "C++ compiler"},
    {"ar", "Create and modify static libraries"},
    {"ranlib", "Generate the index of a static library"},
    {"objcopy", "Copy and transform object files"},
    {"strip", "Remove symbols and debug information"},
    {"nm", "List the symbols of an object file"},
    {"readelf", "Display the structure of an ELF file"},
}
for _, tool in ipairs(TOOLS) do
    app:command(tool[1], tool[2], function(ctx)
        ctx:error("%s is run by the backend, before the command line", tool[1])
    end):passthrough():section("Drop-in tools (same arguments as their LLVM/binutils counterparts)")
end

app:epilog("The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is "
    .. "the same as `luna cc hello.c`.")

return app
