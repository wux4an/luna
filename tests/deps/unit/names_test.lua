-- Dependency names, requirements and the [dependencies] table of Luna.toml
-- (internals/specs/dependencies.md).
local test = require("@std.test")
local toml = require("@std.toml")
local names = require("luna.cmd.deps.names")
local req = require("luna.cmd.deps.req")
local config = require("luna.cmd.lib.config")

test.describe("names", function()
  test("a git name is <host>/<path>", function()
    local git = assert(names.parse("github.com/rxi/json.lua"))
    test.eq({ git.name, git.host, git.path }, { "github.com/rxi/json.lua", "github.com", "rxi/json.lua" })
    test.eq(assert(names.parse("git.sr.ht/~sircmpwn/x")).path, "~sircmpwn/x")
    test.eq(assert(names.parse("gitlab.com/a/b/c")).path, "a/b/c")
  end)

  test("what is neither is E1201", function()
    for _, bad in ipairs({ "", "inspect", "https://github.com/a/b", "github.com/a", "github.com/a/b.git", "a/b/c",
      "github.com/a/../b", "pkg:inspect", "github.com:/a/b" }) do
      local parsed, message, code = names.parse(bad)
      test.eq({ parsed, code }, { nil, "E1201" }, bad .. " " .. tostring(message))
    end
  end)

  test("name@spec, commits and directories", function()
    test.eq({ names.split("github.com/a/b@v1.2.0") }, { "github.com/a/b", "v1.2.0" })
    test.eq({ names.split("github.com/a/b") }, { "github.com/a/b" })
    test.ok(names.is_commit("4f1c0de2"))
    test.ok(not names.is_commit("1.2.3"))
    test.ok(not names.is_commit("abc"))
    test.eq(names.dir("github.com/a/b"), "github.com%2Fa%2Fb")
    test.eq(names.dir("github.com/a/a..b"), "github.com%2Fa%2Fa..b")
    test.eq(names.dir(".."), "%2E%2E")
  end)

  test("a package's directory is one component, and no two names share one (review finding M4)", function()
    local list = { "github.com/a/b", "github.com/a/b/c", "github.com/a%2Fb", "github.com/a/b%2Fc", "codeberg.org/a/b",
      "github.com:8080/a/b" }
    local seen = {}
    for _, name in ipairs(list) do
      local dir = names.dir(name)
      test.ok(not dir:find("/", 1, true) and dir ~= "." and dir ~= "..", dir)
      test.ok(not seen[dir], name .. " and " .. tostring(seen[dir]) .. " share " .. dir)
      seen[dir] = name
    end
  end)
end)

test.describe("requirements", function()
  test("git: a tag is a caret", function()
    local r = assert(req.parse("v1.2.0"))
    test.ok(req.satisfied(r, { version = "v1.9.3" }))
    test.ok(req.satisfied(r, { version = "1.2.0" }))
    test.ok(not req.satisfied(r, { version = "v2.0.0" }))
    test.ok(not req.satisfied(r, { version = "v1.1.9" }))
    test.ok(not req.satisfied(r, { version = "v1.3.0-rc.1" }), "no pre-releases unless asked")
    local zero = assert(req.parse("v0.1.2"))
    test.ok(req.satisfied(zero, { version = "v0.1.9" }))
    test.ok(not req.satisfied(zero, { version = "v0.2.0" }), "0.x: below 0.(x+1)")
    local pre = assert(req.parse("v1.3.0-rc.1"))
    test.ok(req.satisfied(pre, { version = "v1.3.0-rc.2" }))
  end)

  test("git: a commit", function()
    local r = assert(req.parse({ commit = "4F1C0DE2" }))
    test.ok(req.satisfied(r, { commit = "4f1c0de2aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }))
    test.ok(not req.satisfied(r, { commit = "5f1c0de2aaaa" }))
    test.eq(req.to_toml(r), '{ commit = "4f1c0de2" }')
    test.eq(req.describe(r), "commit 4f1c0de2")
  end)

  test("git: the table form and what is refused", function()
    test.eq(assert(req.parse({ version = "v1.0.0" })).text, "v1.0.0")
    for _, bad in ipairs({ { commit = "zz" }, { commit = "abc" }, { version = "v1", commit = "4f1c0de2" }, {}, 5,
      "latest", ">= 1.0", "v1.2" }) do
      test.eq((req.parse(bad)), nil, tostring(bad))
    end
  end)

  test("candidates are ordered by semver", function()
    test.eq(req.compare({ version = "v1.10.0" }, { version = "v1.9.0" }), 1)
    test.eq(req.compare({ version = "v1.0.0" }, { commit = "abc" }), 1)
  end)
end)

test.describe("[dependencies] in Luna.toml", function()
  local function load(text)
    local decoded = assert(toml.decode(text))
    return config.validate(decoded)
  end

  test("a table of names and requirements", function()
    local project = assert(load([[
[package]
name = "x"
version = "0.1.0"
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
]]))
    local json = project.dependencies["github.com/rxi/json.lua"]
    test.eq({ json.name, json.requirement.text }, { "github.com/rxi/json.lua", "v0.1.2" })
    test.eq(project.dependencies["codeberg.org/ana/strings"].requirement.commit, "4f1c0de2")
    test.eq(project.dependencies["github.com/kikito/inspect.lua"].requirement.text, "v3.1.3")
    test.eq(project.package.modules, "src")
  end)

  test("no table, no dependencies", function()
    test.eq(assert(load('[package]\nname = "x"\nversion = "0.1.0"\n')).dependencies, {})
  end)

  test("bad names, values and keys point at dependencies.<name>", function()
    local base = '[package]\nname = "x"\nversion = "0.1.0"\n[dependencies]\n'
    for _, case in ipairs({
      { 'inspect = "1"', "E1201", "dependencies.inspect" },
      { '"pkg:inspect" = "1"', "E1201", "dependencies.pkg:inspect" },
      { '"github.com/a/b" = 3', "E0603", "dependencies.github.com/a/b" },
      { '"github.com/a/b" = "latest"', "E0603", "dependencies.github.com/a/b" },
      { '"github.com/a/b" = { commit = "zz" }', "E0603", "dependencies.github.com/a/b" },
      { '"github.com/a/b" = { tag = "v1.0.0" }', "E0602", "dependencies.github.com/a/b.tag" },
    }) do
      local project, err, code = load(base .. case[1] .. "\n")
      test.eq({ project, code }, { nil, case[2] }, case[1])
      test.ok(err:find(case[3], 1, true), err)
    end
  end)

  test("[package] modules is a clean relative path", function()
    local project = assert(load('[package]\nname = "x"\nversion = "0.1.0"\nmodules = "lib"\n'))
    test.eq(project.package.modules, "lib")
    local bad, _, code = load('[package]\nname = "x"\nversion = "0.1.0"\nmodules = "../lib"\n')
    test.eq({ bad, code }, { nil, "E0606" })
  end)
end)
