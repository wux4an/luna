-- luna.cmd.build.targets: from what the user writes to a supported triple.
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local test = require("@std.test")
local targets = require("luna.cmd.build.targets")

local HOST = "x86_64-unknown-linux-musl"

test("no target is the host", function()
  local target = assert(targets.resolve(nil, HOST))
  assert(target.triple == HOST, target.triple)
end)

test("os/arch with friendly names", function()
  assert(assert(targets.resolve("linux/amd64", HOST)).triple == "x86_64-unknown-linux-musl")
  assert(assert(targets.resolve("linux/arm64", HOST)).triple == "aarch64-unknown-linux-musl")
  assert(assert(targets.resolve("linux/rv64", HOST)).triple == "riscv64-unknown-linux-musl")
end)

test("a bare arch assumes linux", function()
  assert(assert(targets.resolve("arm64", HOST)).triple == "aarch64-unknown-linux-musl")
  assert(assert(targets.resolve("riscv64", HOST)).triple == "riscv64-unknown-linux-musl")
end)

test("triples with and without vendor", function()
  assert(assert(targets.resolve("aarch64-linux-musl", HOST)).triple == "aarch64-unknown-linux-musl")
  assert(assert(targets.resolve("x86_64-unknown-linux-musl", HOST)).triple == "x86_64-unknown-linux-musl")
end)

test("unknown architecture", function()
  local target, err = targets.resolve("linux/sparc", HOST)
  assert(target == nil and err:find("sparc"), err)
end)

test("operating systems not supported yet", function()
  for _, spec in ipairs({ "freebsd/amd64", "windows/arm64", "wasm" }) do
    local target, err = targets.resolve(spec, HOST)
    assert(target == nil and err:find("not supported"), spec .. ": " .. tostring(err))
  end
end)

test("windows and macos have their triples", function()
  local windows = assert(targets.resolve("windows/amd64", HOST))
  assert(windows.triple == "x86_64-unknown-windows-gnu" and windows.os == "windows", windows.triple)
  assert(assert(targets.resolve("x86_64-windows-gnu", HOST)).triple == "x86_64-unknown-windows-gnu")
  assert(assert(targets.resolve("macos/arm64", HOST)).triple == "aarch64-apple-darwin")
  assert(assert(targets.resolve("macos/amd64", HOST)).triple == "x86_64-apple-darwin")
  assert(assert(targets.resolve("aarch64-apple-darwin", HOST)).triple == "aarch64-apple-darwin")
  assert(assert(targets.resolve("x86_64-apple-darwin", HOST)).os == "macos")
  assert(targets.label(windows) == "windows-amd64", targets.label(windows))
  assert(targets.label(assert(targets.resolve("macos/arm64", HOST))) == "macos-arm64")
  local target, err = targets.resolve("x86_64-windows-msvc", HOST)
  assert(target == nil and err:find("gnu"), err)
end)

test("only musl on linux", function()
  local target, err = targets.resolve("x86_64-linux-gnu", HOST)
  assert(target == nil and err:find("musl"), err)
end)

test("a bytecode format different from the host's is rejected", function()
  local target, err = targets.resolve("linux/arm", HOST)
  assert(target == nil and err:find("bytecode"), err)
end)
