-- tests/lib/reach.lua (internals/specs/test-selection.md): what a luna process recorded becomes
-- repository paths, and the maps are kept per item with the sha256 they were recorded from.
package.path = "./tests/lib/?.lua;" .. package.path
local fs = require("@std.fs")
local test = require("@std.test")
local reach = require("reach")

local FILES = {
  ["src/cmd/fmt/format.lua"] = true,
  ["src/cmd/fmt/fmt.lua"] = true,
  ["src/cmd/lsp/lsp.lua"] = true,
  ["src/cmd/cmd.lua"] = true,
  ["src/std/http/http.lua"] = true,
  ["src/std/http/server.lua"] = true,
  ["src/std/http/internal/h1.lua"] = true,
  ["src/i18n/es.lua"] = true,
}
local function exists(path) return FILES[path] == true end

local function resolved(lines) return table.concat(reach.resolve(lines, "/repo", exists), " ") end

test("an embedded module is the file it was embedded from", function()
  test.eq(reach.module_path("luna.cmd.fmt.format", exists), "src/cmd/fmt/format.lua")
  test.eq(reach.module_path("luna.cmd.fmt", exists), "src/cmd/fmt/fmt.lua", "<dir>/<dir>.lua is the directory's module")
  test.eq(reach.module_path("luna.cmd", exists), "src/cmd/cmd.lua")
  test.eq(reach.module_path("luna.i18n.es", exists), "src/i18n/es.lua")
  test.eq(reach.module_path("luna.cmd.gone", exists), nil)
end)

test("files inside the repository, modules and natives become paths; @std is kept by module", function()
  test.eq(resolved({
    "f/repo/tests/lint/a_test.lua", "f/repo/build/gen/x.lua", "f/repo/lib/luna/std/x.c", "f/tmp/other/b.lua",
    "f/repo/tests/lint/a_test.lua", "mluna.cmd.fmt.format", "m@std.http.server", "n@std.http.native.h1",
    "n@std.int64", "m@std.gone.deep", "f/repo-other/x.lua", "mluna.cmd.gone",
  }), "src/cmd/fmt/format.lua src/std/gone/ src/std/http/ src/std/int64/ tests/lint/a_test.lua")
end)

test("a luna module reaches the luna modules it requires, however deep, and not what @std it loads", function()
  test.eq(resolved({
    "mluna.cmd.lsp", "eluna.cmd.lsp luna.cmd.fmt.format", "eluna.cmd.fmt.format @std.text",
    "eluna.cmd.doc luna.cmd.doc.site", "eluna.cmd.lsp @std.http.client", "eluna.cmd.fmt.format luna.cmd.lsp",
  }), "src/cmd/fmt/format.lua src/cmd/lsp/lsp.lua")
end)

local function process_symlink(target, link)
  return require("@std.fs").symlink(target, link)
end

test("the app reaches its libraries, not every command it loads to build the command line", function()
  FILES["src/cmd/lib/ui.lua"] = true
  FILES["src/cmd/explain/explain.lua"] = true
  test.eq(resolved({ "mluna.cmd", "eluna.cmd luna.cmd.fmt", "eluna.cmd luna.cmd.lib.ui", "eluna.cmd.fmt luna.cmd.doc" }),
    "src/cmd/cmd.lua src/cmd/lib/ui.lua")
end)

local function with_dir(fn)
  local dir = assert(fs.temp_dir({ prefix = "luna-reachmap-" }))
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test("an item's lines are its own directory's and the run's top ones; a script's are everything", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/reach", "mluna.cmd.test\n"))
    assert(fs.write(dir .. "/a%x/reach", "m@std.http\n", { parents = true }))
    assert(fs.write(dir .. "/a%x/deep/reach", "m@std.http.server\n", { parents = true }))
    assert(fs.write(dir .. "/b%y/reach", "mluna.cmd.lsp\n", { parents = true }))
    local function sorted(lines)
      table.sort(lines)
      return table.concat(lines, " ")
    end
    test.eq(sorted(reach.collect(dir, "a%x")), "m@std.http m@std.http.server mluna.cmd.test")
    -- what the runner loaded to start is not what the items use: its @std never reaches them
    assert(fs.write(dir .. "/reach", "mluna.cmd.test\nm@std.csv\nn@std.csv.native\nf/repo/src/std/csv/csv.lua\n" ..
      "f/repo/src/cmd/test/test.lua\neluna.cmd.test @std.csv\n"))
    test.eq(sorted(reach.collect(dir, "a%x")),
      "eluna.cmd.test @std.csv f/repo/src/cmd/test/test.lua m@std.http m@std.http.server mluna.cmd.test")
    assert(fs.write(dir .. "/reach", "mluna.cmd.test\n"))
    test.eq(sorted(reach.collect(dir, "tests%run%run.sh")), "m@std.http m@std.http.server mluna.cmd.lsp mluna.cmd.test")
  end)
end)

test("a map is kept with the item's sha256, and another format or a damaged file is no map", function()
  with_dir(function(dir)
    reach.save(dir, "tests%x%a_test.lua", { sha = "ab12", luna = "271-5", paths = { "src/a.lua", "src/std/b/" } })
    local map = reach.load(dir, "tests%x%a_test.lua")
    test.eq(map.sha, "ab12")
    test.eq(map.luna, "271-5")
    test.eq(table.concat(map.paths, " "), "src/a.lua src/std/b/")
    test.eq(reach.load(dir, "tests%x%missing"), nil)
    assert(fs.write(dir .. "/old.txt", "luna-reach 0\nitem ab12\nluna 1\nsrc/a.lua\n"))
    test.eq(reach.load(dir, "old"), nil)
    assert(fs.write(dir .. "/bad.txt", "garbage"))
    test.eq(reach.load(dir, "bad"), nil)
    reach.drop(dir, "tests%x%a_test.lua")
    test.eq(reach.load(dir, "tests%x%a_test.lua"), nil)
  end)
end)

test("the sha of a file changes with its text", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/f", "one"))
    local first = reach.sha(dir .. "/f")
    assert(fs.write(dir .. "/f", "two"))
    test.ok(first ~= reach.sha(dir .. "/f"))
    test.eq(reach.sha(dir .. "/none"), nil)
  end)
end)

test("a csv change reaches csv's items and not the runner's start (the parent's @std is dropped)", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/reach", "mluna.cmd.test\nm@std.csv\nn@std.csv.native\n"))
    assert(fs.write(dir .. "/x%2Fy/reach", "m@std.json\n", { parents = true }))
    test.eq(table.concat(reach.resolve(reach.collect(dir, "x%2Fy"), "/repo", exists), " "),
      "src/std/json/", "the item's own reach")
  end)
end)

test("a file recorded through a link to the checkout is the repository's file", function()
  with_dir(function(dir)
    assert(fs.mkdir(dir .. "/real/src/cmd", { parents = true }))
    assert(fs.write(dir .. "/real/src/cmd/a.lua", "return {}\n"))
    assert(process_symlink(dir .. "/real", dir .. "/link"))
    local root = assert(fs.realpath(dir .. "/real"))
    test.eq(table.concat(reach.resolve({ "f" .. dir .. "/link/src/cmd/a.lua" }, root, exists), " "), "src/cmd/a.lua")
  end)
end)

test("a partial map is kept as partial, and the skips of a log are attributed to their files", function()
  with_dir(function(dir)
    reach.save(dir, "k", { sha = "ab", luna = "1", paths = { "src/a.lua" }, partial = true })
    local map = reach.load(dir, "k")
    test.eq(map.partial, true)
    test.eq(table.concat(map.paths, " "), "src/a.lua")
    reach.save(dir, "k", { sha = "ab", luna = "1", paths = { "src/a.lua" } })
    test.eq(reach.load(dir, "k").partial, false)
  end)
end)
