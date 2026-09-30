-- luna.internal: native helpers of the pipeline (hashing, processes, bytecode).
-- File helpers are @std.fs (tests/std/fs_test.lua).
local internal = require("luna.internal")
local test = require("@std.test")

test("sha256 with the FIPS 180-2 vectors", function()
    assert(internal.sha256("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    assert(internal.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    assert(internal.sha256("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
        == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
end)

test("sha256 of binary data and of more than one block", function()
    assert(internal.sha256(string.rep("a", 1000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    assert(#internal.sha256("\0\1\2\255") == 64)
end)

test("run runs luna jobs in parallel", function()
    assert(internal.run({{"--version"}, {"--version"}, {"--version"}}, 2) == true)
end)

test("run reports the first failing job and its code", function()
    local ok, index, code = internal.run({{"--version"}, {"cc", "-c", "/nonexistent.c"}}, 1)
    assert(ok == nil and index == 2 and code ~= 0, tostring(index) .. " " .. tostring(code))
end)

test("prefix contains lib/luna", function()
    local prefix = internal.prefix()
    assert(require("@std.fs").is_dir(prefix .. "/lib/luna"), prefix)
end)

test("self_exe, cpus and pid", function()
    assert(internal.self_exe():find("/luna$"), internal.self_exe())
    assert(internal.cpus() >= 1)
    assert(internal.pid() > 0)
end)
