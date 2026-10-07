-- How xmake compiles a native @std module (src/std/<name>/): by default
-- every .c of the module and of its deps/<lib>/ (not under included/),
-- each deps/<lib>/ (and its included/) an include path; an optional
-- build.conf adds defines and include paths and can list the sources
-- (docs/specs/std-conventions.md, "Build manifest"). Parsed as
-- src/cmd/build/runtime.lua's std_build_conf parses it for `luna build`.

local function inside(file)
    if file:startswith("/") then
        return false
    end
    local depth = 0
    for _, part in ipairs(file:split("/", {plain = true})) do
        if part == ".." then
            depth = depth - 1
            if depth < 0 then
                return false
            end
        elseif part ~= "." and part ~= "" then
            depth = depth + 1
        end
    end
    return true
end

-- dir/build.conf -> {defines, includes, sources} | nil (no manifest);
-- raises "<file>:<line>: <message>" on an error.
function conf(dir)
    local file = path.join(dir, "build.conf")
    if not os.isfile(file) then
        return nil
    end
    local result = {defines = {}, includes = {}, sources = {}}
    local number = 0
    for line in (io.readfile(file) .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        local function fail(message)
            raise("%s:%d: %s", path.relative(file, os.projectdir()), number, message)
        end
        line = line:trim()
        if line ~= "" and not line:startswith("#") then
            local directive, rest = line:match("^(%S+)%s*(.*)$")
            local list = ({define = "defines", include = "includes", source = "sources"})[directive]
            if not list then
                fail(("unknown directive '%s'"):format(directive))
            elseif rest == "" then
                fail(directive .. " needs a value")
            elseif rest:find("%s") then
                fail(directive .. " takes one " .. (directive == "define" and "value" or "path"))
            elseif directive == "define" then
                if not rest:match("^[%a_][%w_]*$") and not rest:match("^[%a_][%w_]*=") then
                    fail(("invalid define '%s'"):format(rest))
                end
            elseif not inside(rest) then
                fail("path leaves the module: " .. rest)
            elseif directive == "source" and not os.isfile(path.join(dir, rest)) then
                fail("no such source: " .. rest)
            elseif directive == "include" and not os.isdir(path.join(dir, rest)) then
                fail("no such directory: " .. rest)
            end
            table.insert(result[list], rest)
        end
    end
    return result
end

-- Adds the C of the module in dir to target, each file with its include
-- paths and defines; third-party code (under deps/) with -w: it is never
-- changed, so its warnings are not ours to fix (`luna build` compiles
-- everything with -w).
function add(target, dir)
    local manifest = conf(dir)
    local libs = os.dirs(path.join(dir, "deps/*"))
    local includes = {}
    for _, lib in ipairs(libs) do
        table.insert(includes, lib)
        if os.isdir(path.join(lib, "included")) then
            table.insert(includes, path.join(lib, "included"))
        end
    end
    local defines = {}
    if manifest then
        for _, include in ipairs(manifest.includes) do
            table.insert(includes, path.join(dir, include))
        end
        defines = manifest.defines
    end
    local own = {includedirs = includes, defines = defines}
    local third_party = {includedirs = includes, defines = defines, cflags = "-w"}
    if manifest and #manifest.sources > 0 then
        for _, source in ipairs(manifest.sources) do
            target:add("files", path.join(dir, source), source:startswith("deps/") and third_party or own)
        end
        return
    end
    if #os.files(path.join(dir, "*.c")) > 0 then
        target:add("files", path.join(dir, "*.c"), own)
    end
    for _, lib in ipairs(libs) do
        if #os.files(path.join(lib, "**.c")) > 0 then
            target:add("files", path.join(lib, "**.c|included/**.c"), third_party)
        end
    end
end
