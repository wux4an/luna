-- Runs a command inside the gen0 container (scripts/gen0/Dockerfile), with
-- the repo mounted at the same absolute path and the user's UID, so that
-- the generated files are not owned by root.
import("lib.detect.find_tool")

-- scripts/alpine.lock -> {branch = ..., llvm_tag = ..., gen0 = {"pkg=ver", ...}}
function lock()
  local result = { gen0 = {} }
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
  os.vrunv(docker.program, { "build", "--quiet", "-t", image,
    "--build-arg", "ALPINE_BRANCH=" .. pinned.branch:gsub("^v", ""),
    "--build-arg", "PACKAGES=" .. table.concat(pinned.gen0, " "),
    path.join(root, "scripts/gen0") })

  local args = { "run", "--rm", "--user", user,
    "-e", "HOME=/tmp", "-e", "LUNA_JOBS=" .. (os.getenv("LUNA_JOBS") or "2"),
    "-v", root .. ":" .. root, "-w", root, image }
  table.join2(args, argv)
  os.execv(docker.program, args)
end

-- Where gen 0 comes from (internals/specs/release-pipeline.md, phase 5): "seed" (the default: the release pinned in
-- scripts/seed.lock and `luna task backend`, no docker) or "docker" (from nothing, in the container:
-- `xmake f --gen0=docker`, or LUNA_GEN0=docker).
function mode()
  local value = os.getenv("LUNA_GEN0")
  if not value or value == "" then
    value = try({ function() return import("core.project.config").get("gen0") end })
  end
  value = value or "seed"
  assert(value == "seed" or value == "docker", "gen0 is seed or docker, not " .. tostring(value))
  return value
end

-- What defines gen 0: the lock, the container's files, the target script and the backend's sources.
-- build/gen0/xmake.stamp lists their sha256s once gen 0 was built from them, so a build that finds
-- it current (a restored CI cache, or nothing changed) needs no docker at all.
local function inputs()
  local root = os.projectdir()
  if mode() == "seed" then
    -- the seed and what makes the backend from it
    local files = { path.join(root, "scripts/seed.lock"), path.join(root, "scripts/backend.lock"),
      path.join(root, "scripts/alpine.lock"), path.join(root, "xmake.lua"), path.join(root, "scripts/xmake/gen0.lua"),
      path.join(root, "scripts/xmake/seed.lua") }
    table.join2(files, os.files(path.join(root, "scripts/lib/backend*.lua")), os.files(path.join(root, "src/backend/**")))
    table.sort(files)
    local parts = { "mode seed" }
    for _, file in ipairs(files) do
      table.insert(parts, path.relative(file, root) .. " " .. hash.sha256(file))
    end
    return table.concat(parts, "\n")
  end
  -- (xmake.lua and this file are the container's side too: gen 0's link is described there)
  local files = { path.join(root, "scripts/alpine.lock"), path.join(root, "scripts/target.sh"),
    path.join(root, "xmake.lua"), path.join(root, "scripts/xmake/gen0.lua") }
  table.join2(files, os.files(path.join(root, "scripts/gen0/*")), os.files(path.join(root, "src/backend/**")))
  table.sort(files)
  local parts = { "mode docker" }
  for _, file in ipairs(files) do
    table.insert(parts, path.relative(file, root) .. " " .. hash.sha256(file))
  end
  return table.concat(parts, "\n")
end

function current()
  local root = os.projectdir()
  local stamp = path.join(root, "build/gen0/xmake.stamp")
  return os.isfile(path.join(root, "build/gen0/luna")) and os.isfile(path.join(root, "build/gen0/clang"))
    and os.isfile(stamp) and io.readfile(stamp):trim() == inputs():trim()
end

function mark()
  io.writefile(path.join(os.projectdir(), "build/gen0/xmake.stamp"), inputs() .. "\n")
end

-- Runs gen 0's build in the container unless it is current.
function build()
  if current() then
    print("luna: gen 0 is current")
    return
  end
  if mode() == "seed" then
    import("seed", { rootdir = path.join(os.projectdir(), "scripts/xmake") }).gen0()
  else
    run({ "sh", "scripts/gen0/build.sh" })
  end
  mark()
end

-- gen 0 compiler (build/gen0/clang): builds it if missing. The luna
-- toolchain's on_check uses it, so that xmake never silently falls back to
-- the system compiler in a fresh clone.
function compiler()
  local cc = path.join(os.projectdir(), "build/gen0/clang")
  if not os.isfile(cc) then
    print("luna: building the gen 0 compiler (%s)...", mode())
    build()
  end
  return os.isfile(cc) and cc or nil
end
