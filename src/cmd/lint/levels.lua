-- The level of every lint (docs/specs/luna-lint.md): its group's default
-- (Clippy's), then `[lint.levels]` of Luna.toml, then the command line's
-- -A, -W and -D (`-D warnings` last: every warning becomes an error). In
-- each layer a lint named by its code or name beats its group.
local codes = require("luna.cmd.diagnostics.codes")

local levels = {}

-- Applies one layer: {key = level} where key is a code, a name or a group.
local function apply(result, layer)
    for _, pass in ipairs({"group", "lint"}) do
        for key, level in pairs(layer) do
            local is_group = codes.GROUPS[key] ~= nil
            if (pass == "group") == is_group then
                if is_group then
                    for _, entry in ipairs(codes.all()) do
                        if entry.group == key and not entry.retired then result[entry.name] = level end
                    end
                else
                    local entry = codes.get(key)
                    if entry and entry.kind == "lint" and not entry.retired then result[entry.name] = level end
                end
            end
        end
    end
end

---Every lint's level by name: "allow", "warn" or "deny".
---@param config? table<string, string> `[lint.levels]`
---@param flags? {allow?: string[], warn?: string[], deny?: string[]} the command line's
---@return table<string, string>
function levels.resolve(config, flags)
    local result = {}
    for _, entry in ipairs(codes.all()) do
        if entry.kind == "lint" and not entry.retired then result[entry.name] = entry.level end
    end
    apply(result, config or {})
    flags = flags or {}
    -- One layer for all the flags (a key given twice: deny over warn over
    -- allow), so a lint named there beats its group whatever the order.
    local warnings_deny, layer = false, {}
    for _, level in ipairs({"allow", "warn", "deny"}) do
        for _, key in ipairs(flags[level] or {}) do
            if level == "deny" and key == "warnings" then warnings_deny = true else layer[key] = level end
        end
    end
    apply(result, layer)
    if warnings_deny then
        for name, level in pairs(result) do
            if level == "warn" then result[name] = "deny" end
        end
    end
    return result
end

---A command line key that names no lint, no group and is not "warnings":
---the first such key, or nil.
---@param flags {allow?: string[], warn?: string[], deny?: string[]}
---@return string?
function levels.unknown(flags)
    for _, level in ipairs({"allow", "warn", "deny"}) do
        for _, key in ipairs(flags[level] or {}) do
            local entry = codes.get(key)
            if not codes.GROUPS[key] and not (entry and entry.kind == "lint")
                and not (level == "deny" and key == "warnings") then
                return key
            end
        end
    end
    return nil
end

return levels
