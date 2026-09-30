-- @std.path (docs/specs/std-path.md). Tables from Go's path/filepath tests,
-- adapted where Luna differs on purpose (marked "Luna:").
local path = require("@std.path")
local test = require("@std.test")

local function each(cases, fn)
    for _, case in ipairs(cases) do
        fn(case[1], case[2], case[3])
    end
end

local CLEAN = {
    {"abc", "abc"}, {"abc/def", "abc/def"}, {"a/b/c", "a/b/c"}, {".", "."}, {"..", ".."},
    {"../..", "../.."}, {"../../abc", "../../abc"}, {"/abc", "/abc"}, {"/", "/"},
    {"", "."}, {"abc/", "abc"}, {"abc/def/", "abc/def"}, {"a/b/c/", "a/b/c"}, {"./", "."},
    {"../", ".."}, {"../../", "../.."}, {"/abc/", "/abc"}, {"abc//def//ghi", "abc/def/ghi"},
    {"//abc", "/abc"}, {"///abc", "/abc"}, {"//abc//", "/abc"}, {"abc//", "abc"},
    {"abc/./def", "abc/def"}, {"/./abc/def", "/abc/def"}, {"abc/.", "abc"},
    {"abc/def/ghi/../jkl", "abc/def/jkl"}, {"abc/def/../ghi/../jkl", "abc/jkl"},
    {"abc/def/..", "abc"}, {"abc/def/../..", "."}, {"/abc/def/../..", "/"},
    {"abc/def/../../..", ".."}, {"/abc/def/../../..", "/"},
    {"abc/def/../../../ghi/jkl/../../../mno", "../../mno"}, {"/../abc", "/abc"},
    {"abc/./../def", "def"}, {"abc//./../def", "def"}, {"abc/../../././../def", "../../def"},
    {"naïve/./日本/..", "naïve"},
}

test("normalize", function()
    each(CLEAN, function(input, want)
        test.eq(path.normalize(input), want, input)
        test.eq(path.normalize(want), want, "idempotent: " .. want)
    end)
end)

test("join", function()
    test.eq(path.join(), ".") -- Luna: Go gives ""
    test.eq(path.join(""), ".")
    test.eq(path.join("", ""), ".")
    test.eq(path.join("a"), "a")
    test.eq(path.join("a", "b"), "a/b")
    test.eq(path.join("a", ""), "a")
    test.eq(path.join("", "b"), "b")
    test.eq(path.join("/", "a"), "/a")
    test.eq(path.join("/", "a/b"), "/a/b")
    test.eq(path.join("/", ""), "/")
    test.eq(path.join("//", "a"), "/a")
    test.eq(path.join("/a", "b"), "/a/b")
    test.eq(path.join("a/", "b"), "a/b")
    test.eq(path.join("a/", ""), "a")
    test.eq(path.join("a", "/b"), "a/b") -- an absolute part does not reset
    test.eq(path.join("src", "lib", "../util.lua"), "src/util.lua")
end)

test("split: dir .. base == p", function()
    each({
        {"a/b", "a/", "b"}, {"a/b/", "a/b/", ""}, {"a/", "a/", ""}, {"a", "", "a"}, {"/", "/", ""},
        {"", "", ""}, {"/a", "/", "a"},
    }, function(input, dir, base)
        test.eq({path.split(input)}, {dir, base}, input)
    end)
end)

test("dirname", function()
    each({
        {"", "."}, {".", "."}, {"/.", "/"}, {"/", "/"}, {"////", "/"}, {"/foo", "/"},
        {"x/", "."}, -- Luna: trailing slashes are ignored (Go: "x")
        {"abc", "."}, {"abc/def", "abc"}, {"a/b/.x", "a/b"}, {"a/b/c.", "a/b"},
        {"a/b/c.x", "a/b"}, {"a/b/", "a"}, {"/srv/app/main.lua", "/srv/app"}, {"a//b", "a"},
    }, function(input, want)
        test.eq(path.dirname(input), want, input)
    end)
end)

test("basename", function()
    each({
        {"", "."}, {".", "."}, {"/.", "."}, {"/", "/"}, {"////", "/"}, {"x/", "x"}, {"abc", "abc"},
        {"abc/def", "def"}, {"a/b/.x", ".x"}, {"a/b/c.", "c."}, {"a/b/c.x", "c.x"}, {"a/b/..", ".."},
    }, function(input, want)
        test.eq(path.basename(input), want, input)
    end)
end)

test("ext and stem", function()
    each({
        {"path.go", ".go", "path"}, {"path.pb.go", ".go", "path.pb"}, {"a.dir/b", "", "b"},
        {"a.dir/b.go", ".go", "b"}, {"archive.tar.gz", ".gz", "archive.tar"},
        {".bashrc", "", ".bashrc"}, -- Luna: a leading dot is not an extension (Go: ".bashrc")
        {".config.lua", ".lua", ".config"}, {"a.", ".", "a"}, {"..", "", ".."}, {".", "", "."},
        {"a.dir/", ".dir", "a"}, -- Luna: trailing slashes are ignored (Go: "")
        {"/", "", "/"}, {"noext", "", "noext"},
    }, function(input, ext, stem)
        test.eq(path.ext(input), ext, input)
        test.eq(path.stem(input), stem, input)
    end)
end)

test("with_ext", function()
    test.eq(path.with_ext("a/b.tar.gz", ".zip"), "a/b.tar.zip")
    test.eq(path.with_ext("a/b.tar.gz", "zip"), "a/b.tar.zip")
    test.eq(path.with_ext("a/b", ".lua"), "a/b.lua")
    test.eq(path.with_ext("a/b.lua", ""), "a/b")
    test.eq(path.with_ext(".bashrc", ".bak"), ".bashrc.bak")
    test.eq(path.with_ext("./x/y.c/", ".o"), "x/y.o")
end)

test("parts", function()
    test.eq(path.parts("/a/b"), {"/", "a", "b"})
    test.eq(path.parts("a//b/../c/"), {"a", "c"})
    test.eq(path.parts("."), {})
    test.eq(path.parts(""), {})
    test.eq(path.parts("/"), {"/"})
    test.eq(path.parts("../x"), {"..", "x"})
end)

test("is_absolute", function()
    test.eq(path.is_absolute("/a"), true)
    test.eq(path.is_absolute("/"), true)
    test.eq(path.is_absolute("a/b"), false)
    test.eq(path.is_absolute(""), false)
    test.eq(path.is_absolute("./a"), false)
end)

test("relative", function()
    each({
        {"a/b", "a/b", "."}, {"a/b/.", "a/b", "."}, {"a/b", "a/b/.", "."}, {"./a/b", "a/b", "."},
        {"a/b", "./a/b", "."}, {"ab/cd", "ab/cde", "../cde"}, {"ab/cd", "ab/c", "../c"},
        {"a/b", "a/b/c/d", "c/d"}, {"a/b", "a/b/../c", "../c"}, {"a/b/../c", "a/b", "../b"},
        {"a/b/c", "a/c/d", "../../c/d"}, {"a/b", "c/d", "../../c/d"}, {"a/b/c/d", "a/b", "../.."},
        {"a/b/c/d", "a/b/", "../.."}, {"a/b/c/d/", "a/b", "../.."}, {"a/b/c/d/", "a/b/", "../.."},
        {"../../a/b", "../../a/b/c/d", "c/d"}, {"/a/b", "/a/b", "."}, {"/a/b/.", "/a/b", "."},
        {"/a/b", "/a/b/.", "."}, {"/ab/cd", "/ab/cde", "../cde"}, {"/ab/cd", "/ab/c", "../c"},
        {"/a/b", "/a/b/c/d", "c/d"}, {"/a/b", "/a/b/../c", "../c"}, {"/a/b/../c", "/a/b", "../b"},
        {"/a/b/c", "/a/c/d", "../../c/d"}, {"/a/b", "/c/d", "../../c/d"},
        {"/a/b/c/d", "/a/b", "../.."}, {"/a/b/c/d", "/a/b/", "../.."}, {"/a/b/c/d/", "/a/b", "../.."},
        {"/a/b/c/d/", "/a/b/", "../.."}, {"/../../a/b", "/../../a/b/c/d", "c/d"}, {".", "a/b", "a/b"},
        {".", "..", ".."}, {"/srv/app", "/srv/lib/x", "../lib/x"}, {"/", "/a", "a"}, {"/a", "/", ".."},
    }, function(base, target, want)
        test.eq(path.relative(base, target), want, base .. " -> " .. target)
    end)
end)

test("relative: impossible cases are invalid", function()
    each({{"..", "a"}, {"../..", ".."}, {"a", "/a"}, {"/a", "a"}}, function(base, target)
        local value, err, code = path.relative(base, target)
        test.eq(value, nil, base .. " -> " .. target)
        test.ok(err:find("^path%.relative: "), err)
        test.eq(code, "invalid")
    end)
end)

test("starts_with: by whole components", function()
    test.eq(path.starts_with("/srv/app", "/srv"), true)
    test.eq(path.starts_with("/srv/app", "/srv/app/"), true)
    test.eq(path.starts_with("/srv2", "/srv"), false)
    test.eq(path.starts_with("/srv", "/"), true)
    test.eq(path.starts_with("a/b", "a"), true)
    test.eq(path.starts_with("a/b", "."), true)
    test.eq(path.starts_with("../a", "."), false)
    test.eq(path.starts_with("a", "/"), false)
    test.eq(path.starts_with("/a", "a"), false)
    test.eq(path.starts_with("a/../b", "a"), false)
end)

test("dirname, basename and join agree with normalize", function()
    for _, case in ipairs(CLEAN) do
        local p = case[1]
        test.eq(path.join(path.dirname(p), path.basename(p)), path.normalize(p), p)
    end
end)

test("programming errors raise", function()
    test.raises(function() path.normalize(nil) end, "bad argument #1 to 'normalize'")
    test.raises(function() path.join("a", 1) end, "bad argument #2 to 'join'")
    test.raises(function() path.relative("a") end, "bad argument #2 to 'relative'")
end)

test("separator and the alias", function()
    test.eq(path.separator, "/")
    test.ok(require("std.path") == path)
end)
