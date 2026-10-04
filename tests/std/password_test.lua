-- @std.password (docs/specs/std-password.md): Argon2id PHC strings and
-- bcrypt verification, interoperable with the reference implementations.
local crypto = require("@std.crypto")
local password = require("@std.password")
local test = require("@std.test")

-- Made by the reference `argon2` CLI 20190702 and by Python's argon2-cffi
-- and bcrypt (Alpine 3.22), from the passwords shown.
local REFERENCE = {
    {"correct horse", "$argon2id$v=19$m=19456,t=2,p=1$c29tZXNhbHRzb21lc2FsdA$k9ohroejZy1PN5E1SbHNPug6vB8eQAahb5SOAp6iGF4"},
    {"luna", "$argon2id$v=19$m=65536,t=3,p=4$MDEyMzQ1Njc4OWFiY2RlZg$wYsMIyARmrqL5UK+8epWf2jEy1kUmmd75H5Agum/ibM"},
    {"correct horse", "$argon2id$v=19$m=65536,t=3,p=4$oxOJ7wuDHRbh2bkFvVmatg$cfHWpWTeoj2HF+oVm2p8MIcn5pUI5e2vOxp3W8FsEoA"},
    {("x"):rep(100), "$argon2id$v=19$m=8192,t=1,p=2$JgCm0Ti4N7E$TH8/Us7gdH0So6KXjmjx5w"},
    {"correct horse", "$2a$05$MURi/q1denbVrTsxh6.RjOqoXKPQTxObX.tejsb0ELkLAnY2l4MmS"},
    {"correct horse", "$2b$05$KmpKH94WjqFQwsaLnvrSxujk.Mz.98EEK73XuAApGMbw3PXdc34q."},
    {"correct horse", "$2y$04$SBr2ruCFdI/7TnyfqcjLVuKoYv/vRxqB5rpZKGRtna8sCo54gVNl."},
    {("y"):rep(72), "$2b$04$dm7mCwNhALTxEWxGu.mIde60/X2EoNmfeL./.eVRYy6kmMsNwF2lC"},
}

-- PHC base64 (standard alphabet, no padding) -> bytes, for the test only.
local function unb64(s)
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local bits, out = "", {}
    for c in s:gmatch(".") do
        local v = alphabet:find(c, 1, true) - 1
        for i = 5, 0, -1 do bits = bits .. (math.floor(v / 2 ^ i) % 2) end
    end
    for i = 1, #bits - 7, 8 do out[#out + 1] = string.char(tonumber(bits:sub(i, i + 7), 2)) end
    return table.concat(out)
end

test.describe("hash and verify", function()
    test("a PHC string with the defaults (OWASP's minimum)", function()
        local stored = password.hash("correct horse")
        test.ok(stored:match("^%$argon2id%$v=19%$m=19456,t=2,p=1%$[%w+/]+%$[%w+/]+$"), stored)
        local salt, hash = stored:match("%$([%w+/]+)%$([%w+/]+)$")
        test.eq({#unb64(salt), #unb64(hash)}, {16, 32})
        test.eq(password.verify("correct horse", stored), true)
        test.eq(password.verify("correct horsf", stored), false)
        test.eq(password.verify("", stored), false)
        test.ok(password.hash("correct horse") ~= stored, "a fresh salt each time")
    end)

    test("options", function()
        local stored = password.hash("pw", {memory = 8192, iterations = 1, parallelism = 2})
        test.ok(stored:find("$m=8192,t=1,p=2$", 1, true), stored)
        test.eq(password.verify("pw", stored), true)
        test.raises(function() password.hash("pw", {memory = 4096}) end, "memory")
        test.raises(function() password.hash("pw", {iterations = 0}) end, "iterations")
        test.raises(function() password.hash("pw", {memroy = 1}) end, "unknown option")
        test.raises(function() password.hash(1) end, "string expected")
    end)

    test("empty and long passwords", function()
        test.eq(password.verify("", password.hash("", {memory = 8192, iterations = 1})), true)
        local long = ("p"):rep(1000)
        local stored = password.hash(long, {memory = 8192, iterations = 1})
        test.eq({password.verify(long, stored), password.verify(long .. "!", stored)}, {true, false})
    end)
end)

test.describe("interoperability", function()
    test("hashes from the reference implementations verify", function()
        for _, case in ipairs(REFERENCE) do
            test.eq(password.verify(case[1], case[2]), true, case[2])
            test.eq(password.verify("?" .. case[1]:sub(2), case[2]), false, case[2])
        end
    end)

    test("bcrypt counts only the first 72 bytes, as bcrypt does", function()
        test.eq(password.verify(("y"):rep(73), REFERENCE[8][2]), true)
    end)

    test("our Argon2id gives the reference CLI's bytes", function()
        local expected = unb64("k9ohroejZy1PN5E1SbHNPug6vB8eQAahb5SOAp6iGF4")
        local got = crypto.argon2id("correct horse", "somesaltsomesalt", {memory = 19456, iterations = 2, parallelism = 1})
        test.eq(got, expected)
    end)
end)

test.describe("needs_rehash and malformed hashes", function()
    test("needs_rehash", function()
        local stored = password.hash("pw", {memory = 8192, iterations = 1})
        test.eq(password.needs_rehash(stored, {memory = 8192, iterations = 1}), false)
        test.eq(password.needs_rehash(stored), true, "weaker than the defaults")
        test.eq(password.needs_rehash(password.hash("pw")), false)
        test.eq(password.needs_rehash(REFERENCE[3][2]), false, "stronger than the defaults")
        test.eq(password.needs_rehash(REFERENCE[5][2]), true, "bcrypt")
        test.eq(password.needs_rehash(REFERENCE[3][2], {memory = 131072}), true)
        local v, _, code = password.needs_rehash("garbage")
        test.eq({v, code}, {nil, "invalid"})
    end)

    test("malformed strings are invalid", function()
        for _, bad in ipairs({"", "garbage", "$argon2id$v=19$m=x,t=2,p=1$c2FsdHNhbHQ$aGFzaA",
            "$argon2id$v=16$m=19456,t=2,p=1$c2FsdHNhbHQ$aGFzaGhhc2hoYXNo", "$argon2i$v=19$m=19456,t=2,p=1$c2FsdHNhbHQ$aGFzaA",
            "$argon2id$v=19$m=19456,t=2,p=1$c2FsdHNhbHQ$", "$argon2id$v=19$m=19456,t=2,p=1$!!!$aGFzaGhhc2hoYXNo",
            "$2a$05$short", "$2c$05$MURi/q1denbVrTsxh6.RjOqoXKPQTxObX.tejsb0ELkLAnY2l4MmS", "$1$salt$md5crypt"}) do
            local v, message, code = password.verify("pw", bad)
            test.eq({v, code}, {nil, "invalid"}, bad)
            test.eq(type(message), "string")
        end
    end)

    test("the alias", function()
        test.ok(require("std.password") == password)
    end)
end)
