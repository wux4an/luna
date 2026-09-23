-- luna.internal: native helpers of the pipeline (files, hashing, processes).
local internal = require("luna.internal")

local failures = {}
local function case(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        failures[#failures + 1] = name .. ": " .. tostring(err)
    end
end

local function temp_dir()
    local name = os.tmpname()
    os.remove(name)
    assert(internal.mkdir_p(name))
    return name
end

case("sha256 with the FIPS 180-2 vectors", function()
    assert(internal.sha256("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    assert(internal.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    assert(internal.sha256("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
        == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
end)

case("sha256 of binary data and of more than one block", function()
    assert(internal.sha256(string.rep("a", 1000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    assert(#internal.sha256("\0\1\2\255") == 64)
end)

case("mkdir_p creates nested directories and is idempotent", function()
    local base = temp_dir()
    local nested = base .. "/a/b/c"
    assert(internal.mkdir_p(nested))
    assert(internal.mkdir_p(nested))
    assert(internal.stat(nested).type == "directory")
end)

case("stat of a file, of a directory and of something missing", function()
    local base = temp_dir()
    local file = base .. "/f.txt"
    local handle = assert(io.open(file, "wb"))
    handle:write("12345")
    handle:close()
    local info = assert(internal.stat(file))
    assert(info.type == "file" and info.size == 5 and info.mtime > 0)
    assert(internal.stat(base).type == "directory")
    assert(internal.stat(base .. "/nope") == nil)
end)

case("list returns the entries without . and ..", function()
    local base = temp_dir()
    for _, name in ipairs({"b.c", "a.c"}) do
        assert(io.open(base .. "/" .. name, "wb")):close()
    end
    internal.mkdir_p(base .. "/sub")
    local names = assert(internal.list(base))
    table.sort(names)
    assert(table.concat(names, ",") == "a.c,b.c,sub", table.concat(names, ","))
    local missing, err = internal.list(base .. "/nope")
    assert(missing == nil and err, "list of something missing should fail")
end)

case("run runs luna jobs in parallel", function()
    assert(internal.run({{"--version"}, {"--version"}, {"--version"}}, 2) == true)
end)

case("run reports the first failing job and its code", function()
    local ok, index, code = internal.run({{"--version"}, {"cc", "-c", "/nonexistent.c"}}, 1)
    assert(ok == nil and index == 2 and code ~= 0, tostring(index) .. " " .. tostring(code))
end)

case("prefix contains lib/luna", function()
    local prefix = internal.prefix()
    assert(internal.stat(prefix .. "/lib/luna").type == "directory", prefix)
end)

case("self_exe, cpus and pid", function()
    assert(internal.self_exe():find("/luna$"), internal.self_exe())
    assert(internal.cpus() >= 1)
    assert(internal.pid() > 0)
end)

if #failures > 0 then
    error(#failures .. " case(s) failed:\n  " .. table.concat(failures, "\n  "), 0)
end
