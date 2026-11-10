-- Runs a command inside the gen 0 container (scripts/gen0/Dockerfile), with the
-- repository mounted at the same absolute path and the user's UID, so that the
-- generated files are not owned by root. The luna path's twin of
-- scripts/xmake/gen0.lua: docker is the one host program a task needs here.
local env = require("@std.env")
local fs = require("@std.fs")
local run = require("scripts.lib.run")

local docker = {}

---scripts/alpine.lock -> `{branch, llvm_tag, gen0 = {"pkg=ver", ...}}`.
---@return {branch: string, llvm_tag: string, gen0: string[]}
function docker.lock()
  local result = { gen0 = {} }
  for line in assert(fs.lines("scripts/alpine.lock")) do
    local fields = {}
    for field in line:gsub("#.*", ""):gmatch("%S+") do fields[#fields + 1] = field end
    if fields[1] == "branch" then
      result.branch = fields[2]
    elseif fields[1] == "llvm-tag" then
      result.llvm_tag = fields[2]
    elseif fields[1] == "gen0" then
      result.gen0[#result.gen0 + 1] = fields[2] .. "=" .. fields[3]
    end
  end
  assert(result.branch and result.llvm_tag and #result.gen0 > 0, "scripts/alpine.lock is incomplete")
  return result
end

---Runs `argv` in the container.
---@param argv string[]
function docker.run(argv)
  local root = run.root()
  local pinned = docker.lock()
  local image = "luna-gen0:" .. pinned.llvm_tag
  run.must({ "docker", "build", "--quiet", "-t", image, "--build-arg",
    "ALPINE_BRANCH=" .. pinned.branch:gsub("^v", ""), "--build-arg", "PACKAGES=" .. table.concat(pinned.gen0, " "),
    root .. "/scripts/gen0" })
  local user = run.output({ "id", "-u" }) .. ":" .. run.output({ "id", "-g" })
  local cmd = { "docker", "run", "--rm", "--user", user, "-e", "HOME=/tmp", "-e",
    "LUNA_JOBS=" .. (env.get("LUNA_JOBS") or "2"), "-v", root .. ":" .. root, "-w", root, image }
  for _, word in ipairs(argv) do cmd[#cmd + 1] = word end
  run.must(cmd)
end

return docker
