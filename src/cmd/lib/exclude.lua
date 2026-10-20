-- `exclude` patterns of Luna.toml ([lint], [fmt]; gitignore's,
-- simplified): one with a `/` is anchored at the project's root
-- (`src/vendor`), one without matches any name (`vendor`, `*.gen.lua`);
-- `*` stays within a name, `?` is one character, `**` any depth.

-- A pattern as a Lua pattern.
local function glob(p)
    return (p:gsub("[%^%$%(%)%%%.%[%]%+%-]", "%%%0"):gsub("%*%*/?", "\1"):gsub("%*", "[^/]*"):gsub("%?", "[^/]")
        :gsub("\1", ".-"))
end

---Whether `rel` (a path relative to the project's root) is under one of
---`patterns`.
---@param rel string
---@param patterns? string[]
---@return boolean
return function(rel, patterns)
    for _, p in ipairs(patterns or {}) do
        p = p:gsub("^/", ""):gsub("/%*%*$", ""):gsub("/$", "")
        local pattern = glob(p)
        if p:find("/", 1, true) then
            if rel:match("^" .. pattern .. "$") or rel:match("^" .. pattern .. "/") then return true end
        else
            for part in rel:gmatch("[^/]+") do
                if part:match("^" .. pattern .. "$") then return true end
            end
        end
    end
    return false
end
