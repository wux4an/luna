-- From what the user writes (--target) to a supported triple.
local t = require("luna.cmd.lib.i18n")

local targets = {}

-- Canonical name (the triple's), aliases and Lua 5.1 bytecode format
-- (size_t width and endianness: bytecode only works between equals).
local ARCHES = {
  x86_64 = { aliases = { "amd64", "x64" }, bits = 64, endian = "little" },
  aarch64 = { aliases = { "arm64" }, bits = 64, endian = "little" },
  riscv64 = { aliases = { "rv64" }, bits = 64, endian = "little" },
  arm = { aliases = { "armv7" }, bits = 32, endian = "little" },
  x86 = { aliases = { "i386", "i686" }, bits = 32, endian = "little" },
}

-- Systems that are planned but have no target bundle yet.
local PLANNED = { freebsd = true, wasm = true, wasi = true }

-- The systems luna builds for besides Linux (internals/specs/release-pipeline.md, phase 3b): the triple of each
-- architecture they support. Linux's are `<arch>-unknown-linux-musl`.
local SYSTEMS = {
  windows = { x86_64 = "x86_64-unknown-windows-gnu" },
  macos = { x86_64 = "x86_64-apple-darwin", aarch64 = "aarch64-apple-darwin" },
}
local SYSTEM_NAMES = { windows = "windows", macos = "macos", darwin = "macos", win32 = "windows" }

local function canonical_arch(name)
  if ARCHES[name] then
    return name
  end
  for arch, info in pairs(ARCHES) do
    for _, alias in ipairs(info.aliases) do
      if alias == name then
        return arch
      end
    end
  end
  return nil
end

-- target: {triple, arch, os} -> "linux-amd64" (the os and the arch's first
-- alias), used in file names and reports.
function targets.label(target)
  local os_name = target.os or "linux"
  local info = ARCHES[target.arch]
  return os_name .. "-" .. (info and info.aliases[1] or target.arch)
end

local function split(text, separator)
  local parts = {}
  for part in (text .. separator):gmatch("(.-)" .. separator) do
    parts[#parts + 1] = part
  end
  return parts
end

-- spec: nil | "os/arch" | "arch" | triple ("aarch64-linux-musl",
-- "x86_64-unknown-linux-musl", "x86_64-windows-gnu", "aarch64-apple-darwin"); host: the host triple.
-- -> {triple, arch, os} | nil, error
function targets.resolve(spec, host)
  local host_arch = host:match("^[^-]+")
  if spec == nil and (host:find("apple%-darwin$") or host:find("%-windows%-gnu$")) then
    -- (luna on macOS or Windows builds for that system unless told otherwise)
    spec = host
  end
  if spec == nil then
    return { triple = host, arch = host_arch, os = "linux" }
  end

  local os_name, arch_name, env
  if spec:find("/") then
    os_name, arch_name = spec:match("^([^/]+)/([^/]+)$")
  elseif spec:find("-") then
    local parts = split(spec, "-")
    arch_name = parts[1]
    if #parts == 3 then
      os_name, env = parts[2], parts[3]
    elseif #parts == 4 then
      os_name, env = parts[3], parts[4]
    elseif #parts == 2 then
      os_name = parts[2]
    end
    -- (apple-darwin is a vendor and a system)
    if os_name == "apple" and env == "darwin" then
      os_name, env = "darwin", nil
    end
  elseif PLANNED[spec] or SYSTEM_NAMES[spec] then
    os_name = spec
    arch_name = SYSTEM_NAMES[spec] and host_arch or nil
  else
    os_name, arch_name = "linux", spec
  end
  if not os_name then
    return nil, t("invalid target: {target}", { target = spec }), "E0401"
  end

  if PLANNED[os_name] then
    return nil, spec .. ": " .. t("operating system not supported yet"), "E0403"
  end
  os_name = SYSTEM_NAMES[os_name] or os_name
  if os_name ~= "linux" and not SYSTEMS[os_name] then
    return nil, spec .. ": " .. t("unknown operating system: {name}", { name = os_name }), "E0401"
  end
  if os_name == "linux" and env and env ~= "musl" then
    return nil, spec .. ": " .. t("only musl is supported on linux"), "E0401"
  end
  if os_name == "windows" and env and env ~= "gnu" then
    return nil, spec .. ": " .. t("only gnu (mingw-w64) is supported on windows"), "E0401"
  end

  local arch = canonical_arch(arch_name)
  if not arch then
    return nil, spec .. ": " .. t("unknown architecture: {name}", { name = arch_name }), "E0401"
  end
  local info, host_info = ARCHES[arch], ARCHES[canonical_arch(host_arch)]
  if info.bits ~= host_info.bits or info.endian ~= host_info.endian then
    return nil, spec .. ": " .. t("its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; "
      .. "target not supported yet", { bits = info.bits, endian = info.endian }), "E0403"
  end
  if os_name ~= "linux" then
    local triple = SYSTEMS[os_name][arch]
    if not triple then
      return nil, spec .. ": " .. t("operating system not supported yet"), "E0403"
    end
    return { triple = triple, arch = arch, os = os_name }
  end
  return { triple = arch .. "-unknown-linux-musl", arch = arch, os = "linux" }
end

return targets
