-- Runs a command inside the gen0 container (scripts/gen0/Dockerfile), with
-- the repo mounted at the same absolute path and the user's UID, so that
-- the generated files are not owned by root.
import("lib.detect.find_tool")

-- scripts/alpine.lock -> {branch = ..., llvm_tag = ..., gen0 = {"pkg=ver", ...}}
function lock()
    local result = {gen0 = {}}
    for line in io.lines(path.join(os.projectdir(), "scripts/alpine.lock")) do
        local fields = line:gsub("#.*", ""):split("%s+")
        if fields[1] == "branch" then
            result.branch = fields[2]
        elseif fields[1] == "llvm-tag" then
            result.llvm_tag = fields[2]
        elseif fields[1] == "gen0" then
            table.insert(result.gen0, fields[2] .. "=" .. fields[3])
        end
    end
    assert(result.branch and result.llvm_tag and #result.gen0 > 0, "scripts/alpine.lock is incomplete")
    return result
end

function run(argv)
    local docker = find_tool("docker")
    assert(docker, "luna needs docker on the host (the toolchain lives in scripts/gen0)")

    local root = os.projectdir()
    local pinned = lock()
    local image = "luna-gen0:" .. pinned.llvm_tag
    local user = os.iorun("id -u"):trim() .. ":" .. os.iorun("id -g"):trim()
    os.vrunv(docker.program, {"build", "--quiet", "-t", image,
                              "--build-arg", "ALPINE_BRANCH=" .. pinned.branch:gsub("^v", ""),
                              "--build-arg", "PACKAGES=" .. table.concat(pinned.gen0, " "),
                              path.join(root, "scripts/gen0")})

    local args = {"run", "--rm", "--user", user,
                  "-e", "HOME=/tmp", "-e", "LUNA_JOBS=" .. (os.getenv("LUNA_JOBS") or "2"),
                  "-v", root .. ":" .. root, "-w", root, image}
    table.join2(args, argv)
    os.execv(docker.program, args)
end

-- gen 0 compiler (build/gen0/clang): builds it if missing. The luna
-- toolchain's on_check uses it, so that xmake never silently falls back to
-- the system compiler in a fresh clone.
function compiler()
    local cc = path.join(os.projectdir(), "build/gen0/clang")
    if not os.isfile(cc) then
        print("luna: building the gen 0 compiler (Alpine container)...")
        run({"sh", "scripts/gen0/build.sh"})
    end
    return os.isfile(cc) and cc or nil
end
