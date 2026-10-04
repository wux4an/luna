-- @std.crypto (docs/specs/std-crypto.md): published test vectors for every
-- primitive, round trips, tampering, and misuse that must raise.
local crypto = require("@std.crypto")
local test = require("@std.test")

local function unhex(s)
    return (s:gsub("%s", ""):gsub("..", function(h) return string.char(tonumber(h, 16)) end))
end

local function hex(s)
    return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

test.describe("hashes", function()
    test("FIPS 180-4, FIPS 202, RFC 7693 and MD5 for \"abc\"", function()
        local abc = {
            md5 = "900150983cd24fb0d6963f7d28e17f72",
            sha1 = "a9993e364706816aba3e25717850c26c9cd0d89d",
            sha224 = "23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7",
            sha256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            sha384 = "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7",
            sha512 = "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a"
                .. "2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
            sha3_224 = "e642824c3f8cf24ad09234ee7d3c766fc9a3a5168d0c94ad73b46fdf",
            sha3_256 = "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532",
            sha3_384 = "ec01498288516fc926459f58e2c6ad8df9b473cb0fc08c2596da7cf0e49be4b298d88cea927ac7f539f1edf228376d25",
            sha3_512 = "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e"
                .. "10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0",
            blake2b = "ba80a53f981c4d0d6a2797b69f12f6e94c212f14685ac4b74b12bb6fdbffa2d1"
                .. "7d87c5392aab792dc252d5de4533cc9518d38aa8dbf1925ab92386edd4009923",
        }
        for alg, digest in pairs(abc) do
            test.eq(crypto.hash(alg, "abc"), digest, alg)
            test.eq(crypto[alg]("abc"), digest, "shortcut " .. alg)
            test.eq(crypto.hash(alg, "abc", {raw = true}), unhex(digest), "raw " .. alg)
        end
    end)

    test("longer messages", function()
        test.eq(crypto.sha256(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        test.eq(crypto.sha256("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
            "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        test.eq(crypto.sha256(("a"):rep(1000000)), "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    end)

    test("blake2b sizes", function()
        test.eq(crypto.blake2b("abc", {size = 32}), "bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319")
        test.eq(#crypto.blake2b("abc", {size = 1, raw = true}), 1)
        test.raises(function() crypto.blake2b("abc", {size = 65}) end, "size")
        test.raises(function() crypto.sha256("abc", {size = 16}) end, "size")
    end)

    test("streaming equals one-shot; digest does not end the stream", function()
        local data = ("0123456789abcdef"):rep(500)
        for _, alg in ipairs({"md5", "sha1", "sha256", "sha512", "sha3_256", "blake2b"}) do
            local h = crypto.hasher(alg)
            local i = 1
            while i <= #data do
                test.ok(h:update(data:sub(i, i + 99)) == h, "chainable")
                i = i + 100
            end
            test.eq(h:digest(), crypto.hash(alg, data), alg)
            test.eq(h:digest({raw = true}), crypto.hash(alg, data, {raw = true}))
            h:update("more")
            test.eq(h:digest(), crypto.hash(alg, data .. "more"), alg .. " continued")
        end
        test.eq(crypto.hasher("blake2b", {size = 32}):update("abc"):digest(), crypto.blake2b("abc", {size = 32}))
    end)

    test("errors", function()
        test.raises(function() crypto.hash("sha999", "x") end, "unknown algorithm")
        test.raises(function() crypto.hash("sha256", 1) end, "string expected")
        test.raises(function() crypto.hash("sha256", "x", {hex = true}) end, "unknown option")
        test.raises(function() crypto.hasher("nope") end, "unknown algorithm")
    end)
end)

test.describe("MACs", function()
    test("RFC 4231 (HMAC-SHA2), HMAC-SHA1 and HMAC-SHA3", function()
        local key = ("\11"):rep(20)
        test.eq(crypto.hmac("sha256", key, "Hi There"), "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7")
        test.eq(crypto.hmac("sha224", key, "Hi There"), "896fb1128abbdf196832107cd49df33f47b4b1169912ba4f53684b22")
        test.eq(crypto.hmac("sha384", key, "Hi There"),
            "afd03944d84895626b0825f4ab46907f15f9dadbe4101ec682aa034c7cebc59cfaea9ea9076ede7f4af152e8b2fa9cb6")
        test.eq(crypto.hmac("sha512", key, "Hi There"), "87aa7cdea5ef619d4ff0b4241a1d6cb02379f4e2ce4ec2787ad0b30545e17cde"
            .. "daa833b7d6b8a702038b274eaea3f4e4be9d914eeb61f1702e696c203a126854")
        test.eq(crypto.hmac("sha256", "Jefe", "what do ya want for nothing?"),
            "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
        test.eq(crypto.hmac("sha256", ("\170"):rep(131), "Test Using Larger Than Block-Size Key - Hash Key First"),
            "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54")
        test.eq(crypto.hmac("sha1", key, "Hi There"), "b617318655057264e28bc0b6fb378c8ef146be00")
        test.eq(crypto.hmac("sha3_256", key, "Hi There"), "ba85192310dffa96e2a3a40e69774351140bb7185e1202cdcc917589f95e16bb")
        test.eq(crypto.hmac("sha256", "", "msg"), "5f576a8d68fe4fb7eb823227246353c0870c3b0e878997341db1226b4bd88d61",
            "an empty key")
        test.eq(crypto.hmac("sha256", "Jefe", "what do ya want for nothing?", {raw = true}),
            unhex("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"))
    end)

    test("blake2b uses its keyed mode", function()
        test.eq(crypto.hmac("blake2b", "Jefe", "what do ya want for nothing?"),
            "380246f80263db862b00d41ebb70e6d26fa97c4b42ae7985991deb963b4317aa"
            .. "33735ff9dc76bd294455731365ab3a9eb67d33f83f98360f2bae5f7a4356e6b1")
        test.eq(crypto.hmac("blake2b", "key", "abc", {size = 16}), "2cf02ae16ac225ee731f9d359d8a1c38")
        test.raises(function() crypto.hmac("blake2b", ("k"):rep(65), "x") end, "64 bytes")
    end)

    test("MD5 is a checksum, never a MAC", function()
        test.raises(function() crypto.hmac("md5", "k", "x") end, "md5")
    end)

    test("equal compares in constant time", function()
        test.eq({crypto.equal("abc", "abc"), crypto.equal("abc", "abd"), crypto.equal("abc", "ab"), crypto.equal("", "")},
            {true, false, false, true})
        test.raises(function() crypto.equal("a", nil) end, "string expected")
    end)
end)

test.describe("key derivation", function()
    test("RFC 5869 (HKDF)", function()
        local okm = crypto.hkdf("sha256", ("\11"):rep(22), {salt = unhex("000102030405060708090a0b0c"),
            info = unhex("f0f1f2f3f4f5f6f7f8f9"), length = 42})
        test.eq(hex(okm), "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865")
        test.eq(hex(crypto.hkdf("sha256", ("\11"):rep(22), {length = 42})),
            "8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8")
        test.eq(hex(crypto.hkdf("sha512", "secret", {salt = "salt", info = "info"})),
            "90e269f053d383c4b2070be93238adf358f3d67bd7b17ca3de95f10a50a8385e"
            .. "66d8241c8c22c91cee75d7bda92e8111236b71b63c8f05973947428074d272f0", "length defaults to the hash size")
        test.raises(function() crypto.hkdf("sha256", "x", {length = 255 * 32 + 1}) end, "length")
        test.raises(function() crypto.hkdf("sha256", "x", {lenght = 3}) end, "unknown option")
    end)

    test("RFC 6070 (PBKDF2-HMAC-SHA1) and SHA-256", function()
        test.eq(hex(crypto.pbkdf2("sha1", "password", "salt", 1, 20)), "0c60c80f961f0e71f3a9b524af6012062fe037a6")
        test.eq(hex(crypto.pbkdf2("sha1", "password", "salt", 2, 20)), "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957")
        test.eq(hex(crypto.pbkdf2("sha1", "password", "salt", 4096, 20)), "4b007901b765489abead49d926f721d065a429c1")
        test.eq(hex(crypto.pbkdf2("sha1", "passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096, 25)),
            "3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038")
        test.eq(hex(crypto.pbkdf2("sha1", "pass\0word", "sa\0lt", 4096, 16)), "56fa6aa75548099dcc37d7f03425e0c3")
        test.eq(hex(crypto.pbkdf2("sha256", "password", "salt", 4096, 32)),
            "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a")
        test.eq(hex(crypto.pbkdf2("sha256", "", "salt", 2, 16)), "62384466264daadc4144018c6bd86464", "an empty password")
        test.raises(function() crypto.pbkdf2("sha256", "p", "s", 0, 32) end, "iterations")
    end)
end)

local SUNSCREEN = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, "
    .. "sunscreen would be it."

-- Flips one bit of byte `i` of `s`.
local function flip(s, i)
    return s:sub(1, i - 1) .. string.char((s:byte(i) + 1) % 256) .. s:sub(i + 1)
end

test.describe("authenticated encryption", function()
    test("RFC 8439 (ChaCha20-Poly1305)", function()
        local key = unhex("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f")
        local nonce, aad = unhex("070000004041424344454647"), unhex("50515253c0c1c2c3c4c5c6c7")
        local sealed = crypto.chacha20_poly1305.encrypt(key, nonce, SUNSCREEN, aad)
        test.eq(hex(sealed), "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d6"
            .. "3dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b36"
            .. "92ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc"
            .. "3ff4def08e4b7a9de576d26586cec64b6116" .. "1ae10b594f09e26a7e902ecbd0600691")
        test.eq(crypto.chacha20_poly1305.decrypt(key, nonce, sealed, aad), SUNSCREEN)
    end)

    test("XChaCha20-Poly1305 (draft-irtf-cfrg-xchacha, A.3.1)", function()
        local key = unhex("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f")
        local nonce = unhex("404142434445464748494a4b4c4d4e4f5051525354555657")
        local aad = unhex("50515253c0c1c2c3c4c5c6c7")
        local sealed = crypto.xchacha20_poly1305.encrypt(key, nonce, SUNSCREEN, aad)
        test.eq(hex(sealed), "bd6d179d3e83d43b9576579493c0e939572a1700252bfaccbed2902c21396cbb"
            .. "731c7f1b0b4aa6440bf3a82f4eda7e39ae64c6708c54c216cb96b72e1213b452"
            .. "2f8c9ba40db5d945b11b69b982c1bb9e3f3fac2bc369488f76b2383565d3fff9"
            .. "21f9664c97637da9768812f615c68b13b52e" .. "c0875924c1c7987947deafd8780acf49")
        test.eq(crypto.xchacha20_poly1305.decrypt(key, nonce, sealed, aad), SUNSCREEN)
    end)

    test("AES-GCM (the GCM specification's test cases 2, 4 and 16)", function()
        local gcm = crypto.aes_gcm
        test.eq(hex(gcm.encrypt(("\0"):rep(16), ("\0"):rep(12), ("\0"):rep(16))),
            "0388dace60b6a392f328c2b971b2fe78" .. "ab6e47d42cec13bdf53a67b21257bddf")
        local p = unhex("d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a72"
            .. "1c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39")
        local iv, aad = unhex("cafebabefacedbaddecaf888"), unhex("feedfacedeadbeeffeedfacedeadbeefabaddad2")
        local k128 = unhex("feffe9928665731c6d6a8f9467308308")
        test.eq(hex(gcm.encrypt(k128, iv, p, aad)), "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e"
            .. "21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e091" .. "5bc94fbc3221a5db94fae95ae7121a47")
        local k256 = k128:rep(2)
        local sealed = gcm.encrypt(k256, iv, p, aad)
        test.eq(hex(sealed), "522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa"
            .. "8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662" .. "76fc6ece0f4e1768cddf8853bb2d551b")
        test.eq(gcm.decrypt(k256, iv, sealed, aad), p)
        test.eq(gcm.decrypt(unhex("000102030405060708090a0b0c0d0e0f1011121314151617"), iv,
            gcm.encrypt(unhex("000102030405060708090a0b0c0d0e0f1011121314151617"), iv, "x"), nil), "x", "AES-192")
    end)

    for _, name in ipairs({"xchacha20_poly1305", "chacha20_poly1305", "aes_gcm"}) do
        local aead = crypto[name]
        local nonce_size = name == "xchacha20_poly1305" and 24 or 12

        test(name .. ": seal/open round trips with a fresh nonce", function()
            local key = crypto.random(32)
            for _, plain in ipairs({"", "x", SUNSCREEN, ("z"):rep(10000)}) do
                local sealed = aead.seal(key, plain)
                test.eq(#sealed, nonce_size + #plain + 16)
                test.eq(aead.open(key, sealed), plain)
                test.eq(aead.open(key, aead.seal(key, plain, {aad = "header"}), {aad = "header"}), plain)
            end
            test.ok(aead.seal(key, "same") ~= aead.seal(key, "same"), "a fresh nonce each time")
            local nonce = ("n"):rep(nonce_size)
            test.eq(aead.seal(key, "m", {nonce = nonce}), nonce .. aead.encrypt(key, nonce, "m"))
        end)

        test(name .. ": any tampering fails authentication", function()
            local key = crypto.random(32)
            local sealed = aead.seal(key, "attack at dawn", {aad = "v1"})
            local function rejected(...)
                local plain, message, code = ...
                test.eq({plain, code}, {nil, "invalid"})
                test.eq(type(message), "string")
            end
            rejected(aead.open(key, flip(sealed, 1), {aad = "v1"})) -- nonce
            rejected(aead.open(key, flip(sealed, nonce_size + 3), {aad = "v1"})) -- ciphertext
            rejected(aead.open(key, flip(sealed, #sealed), {aad = "v1"})) -- tag
            rejected(aead.open(key, sealed, {aad = "v2"})) -- additional data
            rejected(aead.open(key, sealed)) -- additional data missing
            rejected(aead.open(crypto.random(32), sealed, {aad = "v1"})) -- wrong key
            rejected(aead.open(key, sealed:sub(1, nonce_size + 15), {aad = "v1"})) -- too short
            rejected(aead.decrypt(key, sealed:sub(1, nonce_size), flip(sealed:sub(nonce_size + 1), 1), "v1"))
        end)

        test(name .. ": wrong sizes and options raise", function()
            test.raises(function() aead.seal(("k"):rep(31), "x") end, "key")
            test.raises(function() aead.encrypt(("k"):rep(32), ("n"):rep(nonce_size + 1), "x") end, "nonce")
            test.raises(function() aead.seal(("k"):rep(32), "x", {nonce = "short"}) end, "nonce")
            test.raises(function() aead.seal(("k"):rep(32), "x", {add = "typo"}) end, "unknown option")
            test.raises(function() aead.open(("k"):rep(32), 1) end, "string expected")
        end)
    end
end)

test.describe("randomness and the module", function()
    test("random", function()
        test.eq(#crypto.random(0), 0)
        test.eq(#crypto.random(48), 48)
        test.ok(crypto.random(16) ~= crypto.random(16))
        test.raises(function() crypto.random(-1) end, "bad argument")
    end)

    test("the alias", function()
        test.ok(require("std.crypto") == crypto)
    end)
end)
