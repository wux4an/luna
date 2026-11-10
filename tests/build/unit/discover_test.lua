-- luna.cmd.test.discover: which files `luna test` finds.
local fs = require("@std.fs")
local test = require("@std.test")
local discover = require("luna.cmd.test.discover")

local function tree(files)
  local dir = assert(fs.temp_dir())
  for name, text in pairs(files) do
    assert(fs.mkdir(dir .. "/" .. (name:match("^(.*)/[^/]*$") or "."), { parents = true }))
    assert(fs.write(dir .. "/" .. name, text))
  end
  return dir
end

test("a directory with its own Luna.toml is another project and is skipped", function()
  local dir = tree({
    ["a_test.lua"] = "",
    ["sub/b_test.lua"] = "",
    ["fixture/Luna.toml"] = "[package]\nname = \"f\"\n",
    ["fixture/c_test.lua"] = "",
    ["fixture/deeper/d_test.lua"] = "",
  })
  local files = assert(discover.files({ dir }))
  local names = {}
  for i, file in ipairs(files) do names[i] = file:sub(#dir + 2) end
  test.eq(names, { "a_test.lua", "sub/b_test.lua" })
  fs.remove(dir, { recursive = true })
end)

test("a directory asked for by name is entered whatever it holds", function()
  local dir = tree({ ["Luna.toml"] = "[package]\nname = \"f\"\n", ["c_test.lua"] = "" })
  local files = assert(discover.files({ dir }))
  test.eq(#files, 1)
  fs.remove(dir, { recursive = true })
end)
