-- Test files of `luna test`: the ones given, and in directories the
-- test_*.lua and *_test.lua files, recursively and skipping hidden ones.
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")

local discover = {}

function discover.is_test(name)
  return name:match("^test_.*%.lua$") ~= nil or name:match("_test%.lua$") ~= nil
end

-- A benchmark file (`luna test --bench`): bench_*.lua or *_bench.lua that
-- is not a test file (bench_test.lua is a test).
function discover.is_bench(name)
  return (name:match("^bench_.*%.lua$") ~= nil or name:match("_bench%.lua$") ~= nil) and not discover.is_test(name)
end

local function join(dir, name)
  if dir == "." then
    return name
  end
  return (dir:gsub("/+$", "")) .. "/" .. name
end

-- A directory below the one asked for that has its own Luna.toml is another
-- project (a fixture, a vendored package): its tests are its own.
local function walk(dir, files, wanted)
  local names, err = fs.list(dir) -- sorted
  if not names then
    return nil, err
  end
  for _, name in ipairs(names) do
    if name:sub(1, 1) ~= "." then
      local file = join(dir, name)
      local info = fs.stat(file)
      if info and info.type == "dir" then
        if not fs.is_file(file .. "/Luna.toml") then
          local ok, walk_err = walk(file, files, wanted)
          if not ok then
            return nil, walk_err
          end
        end
      elseif info and info.type == "file" and wanted(name) then
        files[#files + 1] = file
      end
    end
  end
  return true
end

-- paths: requested paths (empty = "."); bench: benchmark files instead of
-- tests -> list of files, in order and without repetitions | nil, error
function discover.files(paths, bench)
  if #paths == 0 then
    paths = { "." }
  end
  local found = {}
  for _, path in ipairs(paths) do
    local info = fs.stat(path)
    if not info then
      return nil, t("does not exist: {path}", { path = path })
    end
    if info.type == "dir" then
      local ok, err = walk(path, found, bench and discover.is_bench or discover.is_test)
      if not ok then
        return nil, err
      end
    else
      found[#found + 1] = path
    end
  end
  local files, seen = {}, {}
  for _, file in ipairs(found) do
    if not seen[file] then
      seen[file] = true
      files[#files + 1] = file
    end
  end
  return files
end

return discover
