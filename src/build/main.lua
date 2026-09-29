-- `luna build`: entry of the pipeline. It gets the arguments as `...`.
--   arguments (+ Luna.toml) -> targets -> modules (bytecode) -> @std.embed
--   files -> per target: cached runtime and native @std objects -> link
local cli = require("luna.build.cli")
local codegen = require("luna.build.codegen")
local config = require("luna.project.config")
local embed = require("luna.build.embed")
local resolve = require("luna.build.resolve")
local runtime = require("luna.build.runtime")
local targets = require("luna.build.targets")
local internal = require("luna.internal")

-- User errors: message without a traceback and exit code 1. An unexpected
-- error (a bug) exits with a traceback through the runtime.
local function fail(message)
    io.stderr:write("luna build: ", message, "\n")
    os.exit(1)
end

local function basename(file)
    return file:match("([^/]+)$") or file
end

local function directory(file)
    return file:match("^(.*)/[^/]*$") or "."
end

local function without_dot_slash(file)
    return (file:gsub("^%./", ""))
end

-- Link: C flags of the mode + the link ones. speed/size remove unused
-- sections and the symbols; debug keeps everything.
local LDFLAGS = {
    speed = {"-Wl,--gc-sections", "-s"},
    size = {"-Wl,--gc-sections", "-s"},
    debug = {},
}

-- An absolute path as seen from the current directory (for messages and
-- for the paths the build works with).
local cwd = assert(internal.realpath("."))
local function from_cwd(path)
    if path == cwd then
        return "."
    end
    if path:sub(1, #cwd + 1) == cwd .. "/" then
        return path:sub(#cwd + 2)
    end
    local up, base = "", cwd
    while base ~= "/" and path:sub(1, #base + 1) ~= base .. "/" do
        base = base:match("^(.*)/[^/]*$")
        base = base == "" and "/" or base
        up = up .. "../"
    end
    return up .. path:sub(base == "/" and 2 or #base + 2)
end

local function size_text(bytes)
    if bytes < 1024 then
        return ("%d B"):format(bytes)
    elseif bytes < 1024 * 1024 then
        return ("%d KB"):format(math.floor(bytes / 1024 + 0.5))
    end
    return ("%.1f MB"):format(bytes / (1024 * 1024))
end

local function plural(count, word)
    return ("%d %s%s"):format(count, word, count == 1 and "" or "s")
end

local options, err = cli.parse({...})
if not options then
    fail(err .. "\n\n" .. cli.usage)
end
if options.help then
    io.stdout:write(cli.usage)
    return
end

-- Project mode: no input file, the nearest Luna.toml upwards.
local project
local entry = options.entry
if not entry then
    local root = config.find(".")
    if not root then
        fail("no input file and no Luna.toml in this directory or above: "
            .. "pass a file (luna build app.lua) or create a project (luna init)")
    end
    project, err = config.load(root)
    if not project then
        fail(err)
    end
    entry = from_cwd(root .. "/" .. project.build.entry)
end
local mode = options.optimize or (project and project.build.optimize) or "speed"

local specs = options.targets
if #specs == 0 and project then
    specs = project.build.targets
end
local chosen, seen = {}, {}
for _, spec in ipairs(#specs > 0 and specs or {false}) do
    local target
    target, err = targets.resolve(spec or nil, internal.host_triple())
    if not target then
        fail(err)
    end
    if not seen[target.triple] then
        seen[target.triple] = true
        chosen[#chosen + 1] = target
    end
end
if options.output and #chosen > 1 then
    fail(("-o needs a single target (%d given): with several, each binary is <name>-<os>-<arch>"):format(#chosen))
end

-- One binary per target: <name> with one target, <name>-<os>-<arch> with more.
local base
if project then
    base = from_cwd(project.root .. "/" .. project.build.output .. "/" .. project.package.name)
else
    base = (basename(entry):gsub("%.lua$", ""))
end
for _, target in ipairs(chosen) do
    target.output = options.output or (#chosen == 1 and base or base .. "-" .. targets.label(target))
    if without_dot_slash(target.output) == without_dot_slash(entry) then
        fail(("the output would overwrite the input (%s); choose another one with -o"):format(target.output))
    end
end

local program
program, err = resolve.program(entry)
if not program then
    fail(err)
end
for _, warning in ipairs(program.warnings) do
    io.stderr:write("luna build: warning: ", warning, "\n")
end

-- Files declared with @std.embed.
program.embed, err = embed.resolve(program)
if not program.embed then
    fail(err)
end

-- main.c (data only, the same for every target: they share the bytecode
-- format) in a work directory of this process.
local cache
cache, err = runtime.cache_dir()
if not cache then
    fail(err)
end
local work = ("%s/tmp/%d-link"):format(cache, internal.pid())
local ok, mkdir_err = internal.mkdir_p(work)
if not ok then
    fail(mkdir_err)
end
local main_c = work .. "/main.c"
local handle = assert(io.open(main_c, "wb"))
handle:write(codegen.main_c(program))
handle:close()
local function cleanup()
    os.remove(main_c)
    os.remove(work)
end

-- What the report says about the program (the same for every target).
local lua_modules, std_names = 0, {}
for _, module in ipairs(program.modules) do
    if module.name:match("^@std%.") then
        std_names[#std_names + 1] = module.name:sub(6)
    else
        lua_modules = lua_modules + 1
    end
end
for _, name in ipairs(program.natives) do
    std_names[#std_names + 1] = name
end
table.sort(std_names)
local details = {("lua: %s + %s"):format(program.entry.chunkname:sub(2), plural(lua_modules, "module"))}
if #std_names > 0 then
    details[#details + 1] = "@std: " .. table.concat(std_names, ", ")
end
if #program.embed.files > 0 then
    local bytes = 0
    for _, file in ipairs(program.embed.files) do
        bytes = bytes + file.size
    end
    details[#details + 1] = ("embedded: %s, %s"):format(plural(#program.embed.files, "file"), size_text(bytes))
end

-- One link per target; each output is written to a temporary next to it and
-- published with rename: a failure never leaves a partial binary.
for _, target in ipairs(chosen) do
    local started = internal.now()
    local objects = {}
    local object
    object, err = runtime.object(target, mode, {verbose = options.verbose})
    if not object then
        cleanup()
        fail(err)
    end
    objects[1] = object
    for _, name in ipairs(program.natives) do
        object, err = runtime.std_object(name, target, mode, {verbose = options.verbose})
        if not object then
            cleanup()
            fail(err)
        end
        objects[#objects + 1] = object
    end

    local output = target.output
    ok, mkdir_err = internal.mkdir_p(directory(output))
    if not ok then
        cleanup()
        fail(mkdir_err)
    end
    local temporary = ("%s/.%s.luna-%d"):format(directory(output), basename(output), internal.pid())
    local link = {"cc", "--target=" .. target.triple}
    for _, flag in ipairs(runtime.CFLAGS[mode]) do link[#link + 1] = flag end
    link[#link + 1] = "-I" .. runtime.source_dir()
    link[#link + 1] = "-std=gnu23" -- #embed; only main.c is compiled here
    -- Reproducible debug information: neither the current directory nor
    -- this process's work directory end up in the binary.
    link[#link + 1] = "-fdebug-compilation-dir=."
    link[#link + 1] = "-ffile-prefix-map=" .. work .. "=."
    link[#link + 1] = main_c
    for _, file in ipairs(objects) do link[#link + 1] = file end
    link[#link + 1] = "-o"
    link[#link + 1] = temporary
    for _, flag in ipairs(LDFLAGS[mode]) do link[#link + 1] = flag end
    if options.verbose then
        io.stderr:write("luna ", table.concat(link, " "), "\n")
    end
    if not internal.run({link}, 1) then
        os.remove(temporary)
        cleanup()
        fail("link failed (see the error above)")
    end
    local renamed, rename_err = os.rename(temporary, output)
    if not renamed then
        os.remove(temporary)
        cleanup()
        fail(rename_err)
    end

    if not options.quiet then
        local info = internal.stat(output)
        io.stdout:write(("built %s (%s, %s) %s in %.1f s\n  %s\n"):format(output,
            targets.label(target):gsub("%-", "/", 1), mode, size_text(info and info.size or 0),
            internal.now() - started, table.concat(details, " · ")))
    end
end
cleanup()
