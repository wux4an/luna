-- luna.build.targets: from what the user writes to a supported triple.
local targets = require("luna.build.targets")

local HOST = "x86_64-unknown-linux-musl"

local failures = {}
local function case(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        failures[#failures + 1] = name .. ": " .. tostring(err)
    end
end

case("no target is the host", function()
    local target = assert(targets.resolve(nil, HOST))
    assert(target.triple == HOST, target.triple)
end)

case("os/arch with friendly names", function()
    assert(assert(targets.resolve("linux/amd64", HOST)).triple == "x86_64-unknown-linux-musl")
    assert(assert(targets.resolve("linux/arm64", HOST)).triple == "aarch64-unknown-linux-musl")
    assert(assert(targets.resolve("linux/rv64", HOST)).triple == "riscv64-unknown-linux-musl")
end)

case("a bare arch assumes linux", function()
    assert(assert(targets.resolve("arm64", HOST)).triple == "aarch64-unknown-linux-musl")
    assert(assert(targets.resolve("riscv64", HOST)).triple == "riscv64-unknown-linux-musl")
end)

case("triples with and without vendor", function()
    assert(assert(targets.resolve("aarch64-linux-musl", HOST)).triple == "aarch64-unknown-linux-musl")
    assert(assert(targets.resolve("x86_64-unknown-linux-musl", HOST)).triple == "x86_64-unknown-linux-musl")
end)

case("unknown architecture", function()
    local target, err = targets.resolve("linux/sparc", HOST)
    assert(target == nil and err:find("sparc"), err)
end)

case("operating systems not supported yet", function()
    for _, spec in ipairs({"windows/amd64", "macos/arm64", "wasm"}) do
        local target, err = targets.resolve(spec, HOST)
        assert(target == nil and err:find("not supported"), spec .. ": " .. tostring(err))
    end
end)

case("only musl on linux", function()
    local target, err = targets.resolve("x86_64-linux-gnu", HOST)
    assert(target == nil and err:find("musl"), err)
end)

case("a bytecode format different from the host's is rejected", function()
    local target, err = targets.resolve("linux/arm", HOST)
    assert(target == nil and err:find("bytecode"), err)
end)

if #failures > 0 then
    error(#failures .. " case(s) failed:\n  " .. table.concat(failures, "\n  "), 0)
end
