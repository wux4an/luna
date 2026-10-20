-- LuaLS compiled by luna (docs/specs/luals.md): the source list of its
-- build tool (luamake: make.lua, make/code_format.lua and bee.lua's
-- compile/*.lua) written out once, compiled with `luna cc`/`luna c++
-- --target <triple>` (luna's compiler and the target's bundle, libc++,
-- static), linked and stripped into build/luals/<triple>/lua-language-server.
-- Objects are rebuilt only when their source, their command (flags) or
-- the compiler (gen 0's backend) change.
-- Third-party code: compiled with -w, as every library luna ships.

import("async.runjobs")
import("core.base.hashset")

local VERSION = "3.19.2"

local function src_root()
    return path.join(os.projectdir(), "deps", "luals-" .. VERSION)
end

-- The OS part of a triple ("x86_64-unknown-linux-musl" -> "linux").
local function os_of(triple)
    for _, name in ipairs({"linux", "windows", "darwin", "freebsd", "openbsd", "netbsd"}) do
        if triple:find(name, 1, true) then return name end
    end
    raise("luals: unsupported target %s", triple)
end

-- bee.lua keeps one file per OS family (`_win.cpp`, `/osx/`): the
-- families each OS compiles, as luamake's `need` lists them.
local FAMILIES = {
    linux = {"linux", "posix"}, darwin = {"osx", "posix"}, windows = {"win"},
    freebsd = {"bsd", "posix"}, openbsd = {"bsd", "posix"}, netbsd = {"bsd", "posix"},
}
local ALL_FAMILIES = {"win", "posix", "osx", "linux", "bsd"}

local function bee_sources(root, os_name)
    local keep = hashset.from(FAMILIES[os_name])
    local list = {}
    for _, file in ipairs(os.files(path.join(root, "3rd/bee.lua/bee/**.cpp"))) do
        local rel = path.unix(path.relative(file, root))
        local skip = false
        for _, family in ipairs(ALL_FAMILIES) do
            if not keep:has(family) and (rel:find("_" .. family .. "%.cpp$") or rel:find("/bee/" .. family .. "/", 1, true)) then
                skip = true
            end
        end
        -- luamake leaves out the crash handler on Linux.
        if os_name == "linux" and rel:find("/bee/crash/linux/", 1, true) then skip = true end
        if not skip then table.insert(list, rel) end
    end
    return list
end

-- Every compilation unit: {lang = "c"|"c++", source, flags = {...}}.
function units(triple)
    local root = src_root()
    local os_name = os_of(triple)
    local lua_os = os_name == "darwin" and "LUA_USE_MACOSX" or "LUA_USE_LINUX"
    local bee = "3rd/bee.lua"
    local lua55 = bee .. "/3rd/lua55"
    local list = {}
    local function add(lang, sources, flags)
        for _, source in ipairs(sources) do
            table.insert(list, {lang = lang, source = source, flags = flags})
        end
    end
    local function rel(pattern)
        local out = {}
        for _, file in ipairs(os.files(path.join(root, pattern))) do
            table.insert(out, path.unix(path.relative(file, root)))
        end
        table.sort(out)
        return out
    end
    add("c", {lua55 .. "/onelua.c"}, {"-DMAKE_LIB", "-D" .. lua_os, "-I" .. lua55})
    add("c", rel("3rd/lpeglabel/*.c"), {"-DMAXRECLEVEL=1000", "-I" .. lua55})
    add("c++", {bee .. "/3rd/lua-seri/lua-seri.cpp"}, {"-I" .. lua55})
    add("c++", {bee .. "/3rd/fmt/format.cc"}, {"-I" .. bee .. "/3rd"})
    local bee_list = bee_sources(root, os_name)
    table.sort(bee_list)
    add("c++", bee_list, {"-I" .. bee, "-I" .. lua55})
    add("c++", rel(bee .. "/binding/*.cpp"), {"-DBEE_STATIC", "-I" .. bee, "-I" .. lua55})
    add("c", {bee .. "/3rd/lua-patch/bee_newstate.c"}, {"-DBEE_STATIC", "-I" .. bee, "-I" .. lua55})
    add("c++", {bee .. "/bootstrap/main.cpp", bee .. "/bootstrap/bootstrap_init.cpp"}, {"-D" .. lua_os, "-I" .. bee, "-I" .. lua55})
    -- EmmyLuaCodeStyle (code_format) uses dynamic_cast: compiled with RTTI.
    local style = "3rd/EmmyLuaCodeStyle"
    local style_sources = table.join(rel(style .. "/CodeFormatLib/src/*.cpp"), rel(style .. "/LuaParser/src/**.cpp"),
        {style .. "/Util/src/StringUtil.cpp", style .. "/Util/src/Utf8.cpp"}, rel(style .. "/Util/src/SymSpell/*.cpp"),
        rel(style .. "/Util/src/InfoTree/*.cpp"), rel(style .. "/CodeFormatCore/src/**.cpp"))
    add("c++", style_sources, {"-frtti", "-I" .. style .. "/Util/include", "-I" .. style .. "/CodeFormatCore/include",
        "-I" .. style .. "/LuaParser/include", "-I" .. bee .. "/3rd/lua54", "-I" .. style .. "/3rd/wildcards/include"})
    add("c++", {"make/modules.cpp"}, {"-DCODE_FORMAT", "-I" .. bee, "-I" .. lua55})
    return list
end

-- The object's name: its source path, flattened.
local function object_name(source)
    return source:gsub("[/%.]", "_") .. ".o"
end

-- The files of a target's bundle that every object depends on: its
-- Clang configuration, libc++ and libc (`xmake bundle <arch>` installs them).
local function bundle_files(triple)
    local bundle = path.join(os.projectdir(), "lib/luna/targets", triple)
    local files = {path.join(bundle, "luna.cfg"), path.join(bundle, "usr/lib/libc++.a"), path.join(bundle, "usr/lib/libc.a")}
    for _, file in ipairs(files) do
        if not os.isfile(file) then
            raise("luals: the %s bundle is not installed (missing %s): xmake bundle %s", triple, file, triple:match("^[^-]+"))
        end
    end
    return files
end

-- Builds LuaLS for `triple` with the luna at `luna`; returns the binary's path.
function build(triple, luna)
    local root = src_root()
    assert(os.isdir(root), "luals: deps/luals-" .. VERSION .. " is missing (run xmake)")
    assert(os.isfile(luna), "luals: " .. luna .. " is missing (run xmake)")
    local out = path.join(os.projectdir(), "build", "luals", triple)
    local objdir = path.join(out, "obj")
    os.mkdir(objdir)
    -- The compiler is the backend of gen 0 (luna's frontend changes with
    -- every edit of its Lua and compiles nothing differently), with the
    -- target's bundle.
    local compiler_mtime = os.mtime(path.join(os.projectdir(), "build/gen0/luna"))
    for _, file in ipairs(bundle_files(triple)) do compiler_mtime = math.max(compiler_mtime, os.mtime(file)) end
    local list = units(triple)
    local objects, todo = {}, {}
    for _, unit in ipairs(list) do
        local object = path.join(objdir, object_name(unit.source))
        -- -DNDEBUG: luamake's release mode, as LuaLS's releases are built.
        local argv = {unit.lang == "c" and "cc" or "c++", "--target=" .. triple, "-O2", "-DNDEBUG", "-w",
            unit.lang == "c" and "-std=c11" or "-std=c++17"}
        if unit.lang == "c++" and not table.contains(unit.flags, "-frtti") then table.insert(argv, "-fno-rtti") end
        -- Reproducible: no absolute path of this machine reaches the binary.
        table.join2(argv, {"-ffile-prefix-map=" .. root .. "=luals", "-fdebug-compilation-dir=."})
        table.join2(argv, unit.flags)
        table.join2(argv, {"-c", unit.source, "-o", object})
        local key = table.concat(argv, " ")
        local stamp = object .. ".cmd"
        local fresh = os.isfile(object) and os.isfile(stamp) and io.readfile(stamp) == key
            and os.mtime(object) >= os.mtime(path.join(root, unit.source))
            and os.mtime(object) >= compiler_mtime
        if not fresh then table.insert(todo, {argv = argv, key = key, stamp = stamp}) end
        table.insert(objects, object)
    end
    if #todo > 0 then
        print("luna: compiling LuaLS %s for %s (%d files)", VERSION, triple, #todo)
        runjobs("luals", function(index)
            local job = todo[index]
            os.execv(luna, job.argv, {curdir = root})
            io.writefile(job.stamp, job.key)
        end, {total = #todo, comax = os.default_njob()})
    end
    -- Linked again when an object is newer or the link command (the list
    -- of objects, the flags) changed; stripped to a temporary that is
    -- renamed, so a failure never leaves a binary that looks current.
    local binary = path.join(out, "lua-language-server")
    local link_argv = table.join({"c++", "--target=" .. triple, "-static", "-O2", "-pthread"}, objects)
    local link_stamp = binary .. ".cmd"
    local link_key = table.concat(link_argv, " ")
    local newest = compiler_mtime
    for _, object in ipairs(objects) do newest = math.max(newest, os.mtime(object)) end
    if #todo > 0 or not os.isfile(binary) or os.mtime(binary) < newest
        or not os.isfile(link_stamp) or io.readfile(link_stamp) ~= link_key then
        local linked, stripped = binary .. ".link.tmp", binary .. ".strip.tmp"
        os.execv(luna, table.join(link_argv, {"-o", linked}))
        os.execv(luna, {"strip", "-o", stripped, linked})
        os.rm(linked)
        os.mv(stripped, binary)
        io.writefile(link_stamp, link_key)
    end
    return binary
end

-- Installs a binary built for the host, with LuaLS's Lua, into
-- lib/luna/tools/luals/ as an exact mirror (only what changed is copied,
-- whatever is left over is removed):
--   bin/lua-language-server, bin/main.lua (LuaLS's bootstrap)
--   main.lua, changelog.md (its version), LICENSE, script/, locale/, meta/
--   luna/: src/luals/ (the plugin, luna's lints), luna/library/@std/: every @std module's
--   Lua (src/std/<m>/<m>.lua as @std/<m>.lua, its submodules and internal
--   parts below @std/<m>/), the stubs of native ones included
function install(binary)
    local root = src_root()
    local dest = path.join(os.projectdir(), "lib/luna/tools/luals")
    local files = {
        ["bin/lua-language-server"] = binary,
        ["bin/main.lua"] = path.join(root, "make/bootstrap.lua"),
    }
    for _, name in ipairs({"main.lua", "changelog.md", "LICENSE"}) do
        files[name] = path.join(root, name)
    end
    for _, dir in ipairs({"script", "locale", "meta"}) do
        for _, file in ipairs(os.files(path.join(root, dir, "**"))) do
            files[path.unix(path.relative(file, root))] = file
        end
    end
    local project = os.projectdir()
    for _, file in ipairs(os.files(path.join(project, "src/luals/**.lua"))) do
        files["luna/" .. path.unix(path.relative(file, path.join(project, "src/luals")))] = file
    end
    for _, dir in ipairs(os.dirs(path.join(project, "src/std/*"))) do
        local name = path.filename(dir)
        for _, file in ipairs(table.join(os.files(path.join(dir, "*.lua")), os.files(path.join(dir, "internal/*.lua")))) do
            local relative = path.unix(path.relative(file, dir))
            local target = relative == name .. ".lua" and ("@std/" .. name .. ".lua")
                or ("@std/" .. name .. "/" .. relative)
            files["luna/library/" .. target] = file
        end
    end
    -- A copy is current when it has the source's size and is not older
    -- (os.cp gives it a new mtime); no file is read on a no-op build.
    for relative, file in pairs(files) do
        local copy = path.join(dest, relative)
        if not os.isfile(copy) or os.filesize(copy) ~= os.filesize(file) or os.mtime(copy) < os.mtime(file) then
            os.mkdir(path.directory(copy))
            os.cp(file, copy)
        end
    end
    for _, copy in ipairs(os.files(path.join(dest, "**"))) do
        if not files[path.unix(path.relative(copy, dest))] then
            os.rm(copy)
        end
    end
    -- Directories left empty, deepest first.
    local dirs = os.dirs(path.join(dest, "**"))
    table.sort(dirs, function(a, b) return #a > #b end)
    for _, dir in ipairs(dirs) do
        if #os.filedirs(path.join(dir, "*")) == 0 then os.rmdir(dir) end
    end
end
