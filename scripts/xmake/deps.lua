-- Third-party C sources (scripts/deps.lock): downloaded with xmake's own
-- downloader into .downloads/deps/, checked against their sha256 and
-- extracted to their destination (gitignored). A destination whose stamp
-- matches the lock is left alone, so a build without network works once
-- the archives are cached.
import("net.http")
import("utils.archive")

-- scripts/deps.lock -> {{name, version, url, sha256, license, root, dest, files}, ...}
-- A small TOML subset: [name] sections, `key = "string"` and
-- `key = ["a", "b"]`, comments with #.
function lock()
    local deps, current = {}, nil
    local file = path.join(os.projectdir(), "scripts/deps.lock")
    local number = 0
    for line in io.lines(file) do
        number = number + 1
        line = line:gsub("#.*$", ""):trim()
        local section = line:match("^%[([%w_%-]+)%]$")
        if section then
            current = {name = section}
            table.insert(deps, current)
        elseif line ~= "" then
            local key, value = line:match('^([%w_]+)%s*=%s*(.+)$')
            assert(key and current, ("scripts/deps.lock:%d: expected [name] or key = value"):format(number))
            if value:startswith("[") then
                local list = {}
                for item in value:gmatch('"([^"]*)"') do
                    table.insert(list, item)
                end
                current[key] = list
            else
                current[key] = assert(value:match('^"(.*)"$'), ("scripts/deps.lock:%d: expected a string"):format(number))
            end
        end
    end
    for _, dep in ipairs(deps) do
        for _, key in ipairs({"version", "url", "sha256", "license", "root", "dest", "files"}) do
            assert(dep[key], ("scripts/deps.lock: [%s] has no %s"):format(dep.name, key))
        end
    end
    return deps
end

local function archive_name(dep)
    -- .tar.gz, .tar.bz2, .tar.xz keep both parts: the extractor needs them.
    local ext = dep.url:match("(%.tar%.%w+)$") or dep.url:match("(%.[%w]+)$") or ""
    return ("%s-%s%s"):format(dep.name, dep.version, ext)
end

-- Copies the dependency's files from the extracted tree to its destination.
-- "from => to" renames one file; with a glob, `to` is a directory (relative
-- to the destination, "." for itself) that receives every match flat.
local function install(dep, tree)
    local dest = path.join(os.projectdir(), dep.dest)
    os.tryrm(dest)
    os.mkdir(dest)
    for _, entry in ipairs(dep.files) do
        local from, to = entry:match("^(.-)%s*=>%s*(.+)$")
        if from and from:find("[%*%?]") then
            local matched = os.files(path.join(tree, from))
            assert(#matched > 0, ("%s: %s matches nothing in the archive"):format(dep.name, from))
            local dir = path.join(dest, to)
            os.mkdir(dir)
            for _, source in ipairs(matched) do
                local target = path.join(dir, path.filename(source))
                assert(not os.isfile(target), ("%s: two files flattened to %s"):format(dep.name, target))
                os.cp(source, target)
            end
        elseif from then
            local source = path.join(tree, from)
            assert(os.isfile(source), ("%s: %s is not in the archive"):format(dep.name, from))
            os.mkdir(path.directory(path.join(dest, to)))
            os.cp(source, path.join(dest, to))
        else
            local matched = os.files(path.join(tree, entry))
            assert(#matched > 0, ("%s: %s matches nothing in the archive"):format(dep.name, entry))
            for _, source in ipairs(matched) do
                local target = path.join(dest, path.relative(source, tree))
                os.mkdir(path.directory(target))
                os.cp(source, target)
            end
        end
    end
end

-- `overlay = ["repo/file => installed/path", ...]`: files of the repository
-- copied over the installed tree (a library's configuration header). They
-- are copied again whenever their content differs, so editing the
-- repository's file is enough.
local function apply_overlay(dep)
    local root = os.projectdir()
    for _, entry in ipairs(dep.overlay or {}) do
        local from, to = entry:match("^(.-)%s*=>%s*(.+)$")
        assert(from, ("scripts/deps.lock: [%s] overlay entries are \"from => to\""):format(dep.name))
        local source, target = path.join(root, from), path.join(root, dep.dest, to)
        assert(os.isfile(source), ("%s: overlay %s does not exist"):format(dep.name, from))
        if not os.isfile(target) or io.readfile(target) ~= io.readfile(source) then
            os.mkdir(path.directory(target))
            os.cp(source, target)
        end
    end
end

-- Fetches what is missing and regenerates the tables made from fetched
-- data (@std.utf8's from the UCD, @std.mime's from mime-db, @std.peg's re.lua,
-- @std.http.jar's Public Suffix List, @std.i18n's plural rules from CLDR;
-- @std.datetime's
-- zones come later, see scripts/xmake/tzdata.lua). Cheap when
-- everything is current (stamps), so every user of the dependencies calls
-- it first: the `deps` target, and the luna target before it lists the
-- modules' sources and include paths (the order of targets' on_load is
-- not guaranteed).
function prepare()
    fetch()
    local scripts = path.join(os.projectdir(), "scripts/xmake")
    local generators = {ucd = "unicode", mimedb = "mimedb", lpeg = "lpeg", psl = "psl", cldr = "cldr"}
    for _, dep in ipairs(lock()) do
        if generators[dep.name] then
            import(generators[dep.name], {rootdir = scripts}).update(dep)
        end
    end
    -- The time zones are compiled with the gen 0 compiler, in the luna
    -- target's before_build; their header's directory must exist now.
    import("tzdata", {rootdir = scripts}).ensure()
end

-- Fetches every dependency whose destination is missing or out of date.
function fetch()
    local root = os.projectdir()
    for _, dep in ipairs(lock()) do
        -- The stamp holds what was installed: the archive and how its files
        -- were picked, so changing `files`, `root` or `dest` installs again.
        local stamp = path.join(root, "build/deps", dep.name .. ".stamp")
        local spec = table.concat({dep.sha256, dep.root, dep.dest, table.concat(dep.files, "\n")}, "\n")
        local current = os.isfile(stamp) and io.readfile(stamp):trim() == spec
            and os.isdir(path.join(root, dep.dest))
        if not current then
            local file = path.join(root, ".downloads/deps", archive_name(dep))
            if not os.isfile(file) or hash.sha256(file) ~= dep.sha256 then
                print("luna: downloading %s %s", dep.name, dep.version)
                os.mkdir(path.directory(file))
                os.tryrm(file)
                http.download(dep.url, file .. ".part")
                os.mv(file .. ".part", file)
            end
            local got = hash.sha256(file)
            if got ~= dep.sha256 then
                os.rm(file)
                raise("%s %s: sha256 %s, but scripts/deps.lock says %s", dep.name, dep.version, got, dep.sha256)
            end
            local tree = path.join(root, "build/deps", dep.name)
            os.tryrm(tree)
            archive.extract(file, tree)
            install(dep, path.join(tree, dep.root))
            os.tryrm(tree)
            io.writefile(stamp, spec .. "\n")
        end
        apply_overlay(dep)
    end
end
