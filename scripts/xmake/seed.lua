-- The seed (internals/specs/release-pipeline.md, phase 5): the release luna is built from, pinned in
-- scripts/seed.lock by sha256. xmake downloads and unpacks it with its own tools (never a host compiler), and gen 0
-- is the seed plus `luna task backend` (scripts/lib/seed.lua is the luna path's twin of this file).
import("net.http")
import("utils.archive")

-- scripts/seed.lock -> {version, name, arch = {[arch] = {url, sha256, bytes}}}
function lock()
  local result = { arch = {} }
  for line in io.lines(path.join(os.projectdir(), "scripts/seed.lock")) do
    local fields = line:gsub("#.*", ""):split("%s+")
    if fields[1] == "version" or fields[1] == "name" or fields[1] == "commit" then
      result[fields[1]] = fields[2]
    elseif fields[1] and fields[4] then
      result.arch[fields[1]] = { url = fields[2], sha256 = fields[3], bytes = tonumber(fields[4]) }
    end
  end
  assert(result.version and not table.empty(result.arch), "scripts/seed.lock is incomplete")
  return result
end

-- The seed's name for this machine: amd64, arm64 or rv64.
function host_arch()
  local arch = os.arch()
  if arch == "x86_64" or arch == "x64" then return "amd64" end
  if arch == "arm64" or arch == "aarch64" then return "arm64" end
  if arch == "riscv64" then return "rv64" end
  raise("the seed has no build for the architecture %s", arch)
end

-- Downloads the seed of this machine into .downloads/seed/ (checked against its sha256) and unpacks it into
-- build/seed/ unless that is current. Returns the directory.
function fetch()
  local root = os.projectdir()
  local pinned = lock()
  local info = pinned.arch[host_arch()]
  assert(info, "scripts/seed.lock has no seed for " .. host_arch())
  local dir = path.join(root, "build/seed")
  local mark = path.join(dir, "seed.stamp")
  if os.isfile(path.join(dir, "luna")) and os.isfile(mark) and io.readfile(mark):trim() == info.sha256 then
    return dir
  end
  local file = path.join(root, ".downloads/seed", path.filename(info.url))
  if not os.isfile(file) or hash.sha256(file) ~= info.sha256 then
    print("luna: downloading the seed %s %s (%s)...", pinned.name, pinned.version, host_arch())
    os.mkdir(path.directory(file))
    os.tryrm(file .. ".part")
    http.download(info.url, file .. ".part")
    local got = hash.sha256(file .. ".part")
    if got ~= info.sha256 then
      os.tryrm(file .. ".part")
      raise("the seed: sha256 %s, but scripts/seed.lock says %s", got, info.sha256)
    end
    os.mv(file .. ".part", file)
  end
  os.vrunv("rm", { "-rf", dir })
  -- (the tarball holds one directory: luna-<version>-linux-<arch>/)
  local stage = path.join(root, "build/seed.part")
  os.vrunv("rm", { "-rf", stage })
  os.mkdir(stage)
  archive.extract(file, stage)
  local entries = os.dirs(path.join(stage, "*"))
  assert(#entries == 1 and os.isfile(path.join(entries[1], "luna")), "the seed holds no luna")
  os.mv(entries[1], dir)
  os.vrunv("rm", { "-rf", stage })
  io.writefile(mark, info.sha256 .. "\n")
  return dir
end

-- gen 0 from the seed: build/gen0/{luna,clang,clang++}, the seed's target bundles and Clang's files in lib/, then the
-- backend made by `luna task backend` (lib/luna/host/<triple>/).
function gen0()
  local root = os.projectdir()
  local dir = fetch()
  local out = path.join(root, "build/gen0")
  os.mkdir(out)
  local luna = path.join(out, "luna")
  if not os.isfile(luna) or hash.sha256(luna) ~= hash.sha256(path.join(dir, "luna")) then
    os.vrunv("rm", { "-f", luna })
    os.cp(path.join(dir, "luna"), luna)
  end
  for _, name in ipairs({ "clang", "clang++" }) do
    os.vrunv("ln", { "-sfn", "luna", path.join(out, name) })
  end
  local mark = path.join(out, "seed.stamp")
  local sha = lock().arch[host_arch()].sha256
  if not (os.isfile(mark) and io.readfile(mark):trim() == sha and os.isdir(path.join(root, "lib/luna/targets"))) then
    for _, sub in ipairs({ "lib/luna/targets", "lib/clang" }) do
      os.vrunv("rm", { "-rf", path.join(root, sub) })
      os.mkdir(path.directory(path.join(root, sub)))
      os.vrunv("cp", { "-a", path.join(dir, sub), path.join(root, sub) })
    end
    io.writefile(mark, sha .. "\n")
  end
  os.vrunv(luna, { "task", "backend", "--", "--jobs", os.getenv("LUNA_JOBS") or "2" }, { curdir = root })
end
