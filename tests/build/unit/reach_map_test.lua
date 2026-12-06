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

test("a module reaches what it requires, however deep; the edges of what never ran reach nothing", function()
  test.eq(resolved({
    "mluna.cmd.lsp", "eluna.cmd.lsp luna.cmd.fmt.format", "eluna.cmd.fmt.format @std.text",
    "eluna.cmd.doc luna.cmd.doc.site", "eluna.cmd.lsp @std.http.client", "eluna.cmd.fmt.format luna.cmd.lsp",
  }), "src/cmd/fmt/format.lua src/cmd/lsp/lsp.lua src/std/http/ src/std/text/")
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
