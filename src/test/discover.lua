-- Test files of `luna test`: the ones given, and in directories the
-- test_*.lua and *_test.lua files, recursively and skipping hidden ones.
local fs = require("@std.fs")

local discover = {}

function discover.is_test(name)
    return name:match("^test_.*%.lua$") ~= nil or name:match("_test%.lua$") ~= nil
end

local function join(dir, name)
    if dir == "." then
        return name
    end
    return (dir:gsub("/+$", "")) .. "/" .. name
end

local function walk(dir, files)
    local names, err = fs.list(dir) -- sorted
    if not names then
        return nil, err
    end
    for _, name in ipairs(names) do
        if name:sub(1, 1) ~= "." then
            local file = join(dir, name)
            local info = fs.stat(file)
            if info and info.type == "dir" then
                local ok, walk_err = walk(file, files)
                if not ok then
                    return nil, walk_err
                end
            elseif info and info.type == "file" and discover.is_test(name) then
                files[#files + 1] = file
            end
        end
    end
    return true
end

-- paths: requested paths (empty = ".") -> list of files, in order and
-- without repetitions | nil, error
function discover.files(paths)
    if #paths == 0 then
        paths = {"."}
    end
    local found = {}
    for _, path in ipairs(paths) do
        local info = fs.stat(path)
        if not info then
            return nil, "does not exist: " .. path
        end
        if info.type == "dir" then
            local ok, err = walk(path, found)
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
