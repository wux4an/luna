-- scripts/lib/backend.lua and its pins (internals/specs/release-pipeline.md, phase 2): the lock holds every
-- package of every architecture, with the versions gen 0's lock has, and the file lists have no repeats.
package.path = "./?.lua;" .. package.path
local test = require("@std.test")
local fs = require("@std.fs")
local backend = require("scripts.lib.backend")
local units = require("scripts.lib.backend_units")

local lock = backend.lock()

test.describe("scripts/backend.lock", function()
  test("pins every package for every architecture by sha256", function()
    for arch, info in pairs(backend.ARCHS) do
      -- (macOS has no packages: its backend is compiled from the sources)
      for _, name in ipairs(info.from_sources and {} or units.packages) do
        local entry = lock.apk[arch] and lock.apk[arch][name]
        test.ok(entry, arch .. " " .. name)
        test.ok(entry.sha256:match("^%x+$") and #entry.sha256 == 64, arch .. " " .. name .. " has a sha256")
        test.eq(entry.version, lock.apk.x86_64[name].version)
      end
    end
  end)

  test("pins LLVM's sources at alpine.lock's tag", function()
    test.ok(lock.source.url:find(lock.tag, 1, true), "the URL names " .. lock.tag)
    test.eq(#lock.source.sha256, 64)
  end)

  test("uses the versions of gen 0's pins", function()
    local gen0 = {}
    for line in assert(fs.lines("scripts/alpine.lock")) do
      local kind, name, version = line:match("^(%w+)%s+(%S+)%s+(%S+)")
      if kind == "gen0" then gen0[name] = version end
    end
    for _, name in ipairs({ "llvm22-dev", "llvm22-static", "clang22-dev", "clang22-static", "zlib-static", "zstd-static" }) do
      test.eq(lock.apk.x86_64[name].version, gen0[name], name)
    end
  end)
end)

test.describe("scripts/lib/backend_units.lua", function()
  test("lists each file once", function()
    local seen = {}
    local function check(group, list)
      for _, name in ipairs(list) do
        test.ok(not seen[group .. name], group .. " lists " .. name .. " twice")
        seen[group .. name] = true
      end
    end
    check("common", units.lld_common)
    check("elf", units.lld_elf)
    check("tblgen", units.tblgen)
    for _, tool in ipairs(units.tools) do check(tool.dir, tool.files) end
  end)

  test("names the architectures luna builds for", function()
    test.eq(backend.ARCHS.aarch64.triple, "aarch64-unknown-linux-musl")
    test.eq(backend.ARCHS.riscv64.target, "linux/rv64")
  end)
end)
