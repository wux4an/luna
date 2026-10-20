-- docs/errors.md: every code of the registry (luna.cmd.diagnostics.codes)
-- with its explanation, as `luna --explain` gives it, by range. Generated:
-- `luna run scripts/errors_md.lua > docs/errors.md`; tests/build/unit/
-- codes_test.lua checks the file is current.
local codes = require("luna.cmd.diagnostics.codes")

-- A range's heading: the code's letter and hundreds.
local RANGES = {
    E00 = "General (files, processes)", E01 = "Syntax (the Lua parser)", E02 = "Runtime errors",
    E03 = "Modules", E04 = "`luna build`", E05 = "`@std.embed`", E06 = "Projects (`Luna.toml`, `luna init`)", E07 = "The command line",
    E08 = "`luna test`", E09 = "`luna fmt`", W03 = "Warnings: modules", W04 = "Warnings: `luna build`",
    W09 = "Warnings: `luna fmt`",
    L1 = "Lints: correctness (deny)", L2 = "Lints: suspicious (warn)", L3 = "Lints: style (warn)",
    L4 = "Lints: complexity (warn)", L5 = "Lints: perf (warn)", L6 = "Lints: pedantic (allow)",
    L7 = "Lints: annotations (warn)",
}

local function range_of(code)
    return code:sub(1, 1) == "L" and code:sub(1, 2) or code:sub(1, 3)
end

-- A heading's anchor as GitHub makes it.
local function anchor(text)
    return (text:lower():gsub("[^%w%- ]", ""):gsub(" ", "-"))
end

---The Markdown of docs/errors.md.
---@return string
return function()
    local out = {
        "# luna's error, warning and lint codes",
        "",
        "Generated from `src/cmd/diagnostics/codes/` (`luna run scripts/errors_md.lua > docs/errors.md`);",
        "`luna --explain <code|name>` prints the same text. **E** is an error (luna stops), **W** a",
        "warning luna gives on its own, **L** a lint of `luna lint` (its level comes from its group,",
        "`Luna.toml`'s `[lint.levels]` and `-A`/`-W`/`-D`). A code never changes meaning.",
        "",
    }
    local groups, order = {}, {}
    for _, entry in ipairs(codes.all()) do
        local range = range_of(entry.code)
        if not groups[range] then
            groups[range] = {}
            order[#order + 1] = range
        end
        local list = groups[range]
        list[#list + 1] = entry
    end
    for _, range in ipairs(order) do
        local title = RANGES[range] or range
        out[#out + 1] = ("- [%s](#%s): %d"):format(title, anchor(range .. " " .. title), #groups[range])
    end
    for _, range in ipairs(order) do
        out[#out + 1] = ""
        out[#out + 1] = ("## %s %s"):format(range, RANGES[range] or "")
        for _, entry in ipairs(groups[range]) do
            out[#out + 1] = ""
            out[#out + 1] = ("### %s %s"):format(entry.code, entry.name)
            out[#out + 1] = ""
            local where = entry.kind == "lint" and (" · group `%s`, `%s` by default"):format(entry.group, entry.level) or ""
            out[#out + 1] = ("*%s*%s"):format(entry.summary, where)
                .. (entry.retired and ("\n\n**Retired:** " .. entry.retired .. ".") or "")
            out[#out + 1] = ""
            out[#out + 1] = (entry.explain:gsub("%s+$", ""))
        end
    end
    return table.concat(out, "\n") .. "\n"
end
