-- @std.i18n (docs/specs/std-i18n.md). The plural rules are checked against
-- CLDR's own samples: build/cldr/plurals.xml, fetched through
-- scripts/deps.lock (tests run from the repository's root).
local i18n = require("@std.i18n")
local test = require("@std.test")

local PLURALS = "build/cldr/plurals.xml"

-- "2~16" and "0.0~1.5" expanded, as strings with the endpoints' decimals;
-- "…" dropped.
local function expand(list)
    local samples = {}
    for item in list:gmatch("[^,]+") do
        item = item:match("^%s*(.-)%s*$")
        local lo, hi = item:match("^([%d.]+)~([%d.]+)$")
        if lo then
            local decimals = #(lo:match("%.(%d+)$") or "")
            local from, to = tonumber((lo:gsub("%.", ""))), tonumber((hi:gsub("%.", "")))
            for k = from, to do
                if decimals == 0 then
                    samples[#samples + 1] = tostring(k)
                else
                    local digits = ("%0" .. (decimals + 1) .. "d"):format(k)
                    samples[#samples + 1] = digits:sub(1, -decimals - 1) .. "." .. digits:sub(-decimals)
                end
            end
        elseif item ~= "…" and item ~= "" then
            samples[#samples + 1] = item
        end
    end
    return samples
end

-- {tags = {...}, counts = {{count, samples}, ...}} per group of plurals.xml.
local function cldr_groups()
    local file = assert(io.open(PLURALS, "rb"))
    local content = file:read("*a")
    file:close()
    local groups = {}
    local cardinal = assert(content:match('<plurals type="cardinal">(.-)</plurals>'))
    for tags, body in cardinal:gmatch('<pluralRules locales="([^"]*)">(.-)</pluralRules>') do
        local group = {tags = {}, counts = {}}
        for tag in tags:gmatch("%S+") do group.tags[#group.tags + 1] = (tag:gsub("_", "-")) end
        for count, rule in body:gmatch('<pluralRule count="(%w+)">(.-)</pluralRule>') do
            local samples = {}
            for _, kind in ipairs({"integer", "decimal"}) do
                local list = rule:match("@" .. kind .. "%s+([^@]*)")
                if list then
                    for _, s in ipairs(expand(list)) do samples[#samples + 1] = s end
                end
            end
            group.counts[#group.counts + 1] = {count = count, samples = samples}
        end
        groups[#groups + 1] = group
    end
    return groups
end

test.describe("plural rules", function()
    local groups = cldr_groups()

    test("every CLDR group is here", function()
        local samples = 0
        for _, group in ipairs(groups) do
            for _, entry in ipairs(group.counts) do samples = samples + #entry.samples end
        end
        test.ok(#groups >= 40, ("%d groups"):format(#groups))
        test.ok(samples > 2000, ("%d samples"):format(samples))
    end)

    for _, group in ipairs(groups) do
        test(table.concat(group.tags, " "), function()
            local wrong = {}
            for _, tag in ipairs(group.tags) do
                for _, entry in ipairs(group.counts) do
                    for _, sample in ipairs(entry.samples) do
                        local got = i18n.plural(tag, sample)
                        if got ~= entry.count then
                            wrong[#wrong + 1] = ("%s %s: %s, expected %s"):format(tag, sample, tostring(got), entry.count)
                        end
                        -- An integer sample also as a Lua number.
                        if sample:match("^%d+$") and i18n.plural(tag, tonumber(sample)) ~= entry.count then
                            wrong[#wrong + 1] = ("%s %s (number): %s"):format(tag, sample, tostring(i18n.plural(tag, tonumber(sample))))
                        end
                    end
                end
            end
            test.eq(wrong, {})
        end)
    end

    test("a region falls back to its language, an unknown language to other", function()
        test.eq(i18n.plural("es-PA", 1), "one")
        test.eq(i18n.plural("es_PA", 2), "other")
        test.eq(i18n.plural("pt-BR", 0), "one")
        test.eq(i18n.plural("pt-PT", 0), "other")
        test.eq(i18n.plural("xx", 1), "other")
    end)

    test("operands of decimal strings and numbers", function()
        test.eq(i18n.plural("en", "1"), "one")
        test.eq(i18n.plural("en", "1.0"), "other") -- v = 1: "1.0 files"
        test.eq(i18n.plural("en", 1.5), "other")
        test.eq(i18n.plural("fr", "1c6"), "many")
        test.eq(i18n.plural("ru", -21), "one")
    end)

    test("not a number raises", function()
        test.raises(function() i18n.plural("en", "one") end, "i18n.plural")
        test.raises(function() i18n.plural("en", 0 / 0) end, "i18n.plural")
        test.raises(function() i18n.plural(1, 1) end, "i18n.plural")
    end)
end)
