-- Paths as the user sees them: absolute paths shown relative to the current
-- directory (reports, test headers, diagnostics).
local internal = require("luna.internal")

local paths = {}

-- absolute path -> path relative to the current directory ("." for it,
-- "../x" above it)
function paths.from_cwd(path)
    local cwd = assert(internal.realpath("."))
    if path == cwd then
        return "."
    end
    if path:sub(1, #cwd + 1) == cwd .. "/" then
        return path:sub(#cwd + 2)
    end
    local up, base = "", cwd
    while base ~= "/" and path:sub(1, #base + 1) ~= base .. "/" do
        base = base:match("^(.*)/[^/]*$")
        base = base == "" and "/" or base
        up = up .. "../"
    end
    return up .. path:sub(base == "/" and 2 or #base + 2)
end

return paths
