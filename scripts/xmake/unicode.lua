-- The Unicode tables of @std.utf8 (docs/specs/std-utf8.md), generated from
-- the Unicode Character Database fetched through scripts/deps.lock into one
-- C header (src/std/utf8/deps/unicode/tables.h, gitignored):
--   - two two-level lookups by code point: properties (width, canonical
--     combining class, whether it decomposes) and case mappings (upper,
--     lower, fold), each with deduplicated blocks and the smallest index
--     types that fit;
--   - full canonical decompositions sorted by code point;
--   - the sequences that mappings and decompositions point to;
--   - the primary composites, sorted by (first, second).
-- The header is rewritten only when its content changes, so no-op builds
-- and the bootstrap fixed point hold.

local BLOCK = 128 -- code points per second-level block
local SEQUENCE = 0x200000 -- mappings >= SEQUENCE index the sequence table

local function hex(s) return tonumber(s, 16) end

local function codes(field)
    local list = {}
    for h in field:gmatch("%x+") do table.insert(list, hex(h)) end
    return list
end

-- Lines of a UCD file without comments, split at ';' and trimmed.
local function rows(file)
    local result = {}
    for line in io.lines(file) do
        line = line:gsub("#.*$", "")
        if line:find("%S") then
            local fields = {}
            for field in (line .. ";"):gmatch("([^;]*);") do
                table.insert(fields, field:match("^%s*(.-)%s*$"))
            end
            table.insert(result, fields)
        end
    end
    return result
end

-- "0041..005A" or "0041" -> first, last
local function range(field)
    local first, last = field:match("^(%x+)%.%.(%x+)$")
    if first then return hex(first), hex(last) end
    return hex(field), hex(field)
end

local function load(ucd)
    local gc, ccc, decomposition, upper, lower, fold = {}, {}, {}, {}, {}, {}
    local first_of_range
    for _, f in ipairs(rows(path.join(ucd, "UnicodeData.txt"))) do
        local cp = hex(f[1])
        local function set(c)
            gc[c] = f[3]
            local class = tonumber(f[4])
            if class ~= 0 then ccc[c] = class end
        end
        if f[2]:find(", First>$") then
            first_of_range = cp
        elseif f[2]:find(", Last>$") then
            for c = first_of_range, cp do set(c) end
        else
            set(cp)
            if f[6] ~= "" and not f[6]:find("^<") then decomposition[cp] = codes(f[6]) end
            if f[13] ~= "" then upper[cp] = {hex(f[13])} end
            if f[14] ~= "" then lower[cp] = {hex(f[14])} end
        end
    end
    -- Full mappings without conditions (no locale, no Final_Sigma).
    for _, f in ipairs(rows(path.join(ucd, "SpecialCasing.txt"))) do
        if f[5] == "" then
            local cp = hex(f[1])
            lower[cp] = codes(f[2])
            upper[cp] = codes(f[4])
        end
    end
    -- Full case folding: status C (common) and F (full).
    for _, f in ipairs(rows(path.join(ucd, "CaseFolding.txt"))) do
        if f[2] == "C" or f[2] == "F" then fold[hex(f[1])] = codes(f[3]) end
    end
    local wide = {}
    for _, f in ipairs(rows(path.join(ucd, "EastAsianWidth.txt"))) do
        if f[2] == "W" or f[2] == "F" then
            local first, last = range(f[1])
            for c = first, last do wide[c] = true end
        end
    end
    local excluded = {}
    for _, f in ipairs(rows(path.join(ucd, "DerivedNormalizationProps.txt"))) do
        if f[2] == "Full_Composition_Exclusion" then
            local first, last = range(f[1])
            for c = first, last do excluded[c] = true end
        end
    end
    return {gc = gc, ccc = ccc, decomposition = decomposition, upper = upper, lower = lower, fold = fold,
            wide = wide, excluded = excluded}
end

-- Terminal columns: 0 for controls, combining marks, format characters and
-- Hangul medial vowels and final consonants; 2 for East Asian Wide and
-- Fullwidth; 1 otherwise.
local function width(u, cp)
    local gc = u.gc[cp]
    if cp == 0xAD then return 1 end -- soft hyphen: shown where it breaks
    if gc == "Mn" or gc == "Me" or gc == "Cf" or gc == "Cc" or cp == 0x200B
        or (cp >= 0x1160 and cp <= 0x11FF) or (cp >= 0xD7B0 and cp <= 0xD7FF) then
        return 0
    end
    return u.wide[cp] and 2 or 1
end

function generate(ucd, output, version)
    local u = load(ucd)

    -- Full canonical decompositions (recursive).
    local function decompose(cp, out)
        local d = u.decomposition[cp]
        if not d then table.insert(out, cp) return end
        for _, c in ipairs(d) do decompose(c, out) end
    end

    local sequences, sequence_index = {0}, {}
    local function sequence(list)
        local key = table.concat(list, ",")
        if not sequence_index[key] then
            sequence_index[key] = #sequences
            table.insert(sequences, #list)
            for _, c in ipairs(list) do table.insert(sequences, c) end
        end
        return sequence_index[key]
    end
    -- A mapping: 0 (none), a delta for one code point, or SEQUENCE + index.
    local function mapping(cp, list)
        if not list then return 0 end
        if #list == 1 then return list[1] - cp end
        return SEQUENCE + sequence(list)
    end

    -- Two lookups with their own deduplicated blocks: properties (width,
    -- combining class: few distinct values, one byte per code point) and
    -- mappings (case and decomposition: many values, but few blocks).
    local function lookup(record_of)
        local records, record_index = {}, {}
        local stage1, stage2, block_index = {}, {}, {}
        for block = 0, math.floor(0x10FFFF / BLOCK) do
            local entries = {}
            for cp = block * BLOCK, block * BLOCK + BLOCK - 1 do
                local record = record_of(cp)
                local key = table.concat(record, ",")
                if not record_index[key] then
                    table.insert(records, record)
                    record_index[key] = #records - 1
                end
                table.insert(entries, record_index[key])
            end
            local key = table.concat(entries, ",")
            if not block_index[key] then
                block_index[key] = math.floor(#stage2 / BLOCK)
                for _, e in ipairs(entries) do table.insert(stage2, e) end
            end
            table.insert(stage1, block_index[key])
        end
        return records, stage1, stage2
    end
    local props, props1, props2 = lookup(function(cp)
        return {width(u, cp), u.ccc[cp] or 0, u.decomposition[cp] and 1 or 0}
    end)
    local maps, maps1, maps2 = lookup(function(cp)
        return {mapping(cp, u.upper[cp]), mapping(cp, u.lower[cp]), mapping(cp, u.fold[cp])}
    end)
    -- Full canonical decompositions, sorted by code point (binary search).
    local decomposed = {}
    for cp in pairs(u.decomposition) do table.insert(decomposed, cp) end
    table.sort(decomposed)
    local decomposition_keys, decomposition_values = {}, {}
    for _, cp in ipairs(decomposed) do
        local full = {}
        decompose(cp, full)
        table.insert(decomposition_keys, cp)
        table.insert(decomposition_values, sequence(full))
    end

    -- Primary composites: two-code-point canonical decompositions that are
    -- not excluded from composition. Sorted by (first, second).
    local pairs_ = {}
    for cp, d in pairs(u.decomposition) do
        if #d == 2 and not u.excluded[cp] then
            table.insert(pairs_, {d[1] * 0x200000 + d[2], cp})
        end
    end
    table.sort(pairs_, function(a, b) return a[1] < b[1] end)

    local out = {}
    local function emit(s) table.insert(out, s) end
    -- The smallest unsigned type for an index array.
    local function index_type(values)
        local max = 0
        for _, v in ipairs(values) do if v > max then max = v end end
        return max < 256 and "uint8_t" or "uint16_t"
    end
    local function array(ctype, name, values, per_line)
        emit(("static const %s %s[%d] = {\n"):format(ctype, name, #values))
        for i = 1, #values, per_line do
            local line = {}
            for k = i, math.min(i + per_line - 1, #values) do table.insert(line, tostring(values[k])) end
            emit("    " .. table.concat(line, ", ") .. ",\n")
        end
        emit("};\n\n")
    end
    emit("/* Generated by scripts/xmake/unicode.lua from the Unicode Character\n")
    emit((" * Database %s (scripts/deps.lock). Do not edit. */\n\n"):format(version))
    emit("#ifndef LUNA_UTF8_TABLES_H\n#define LUNA_UTF8_TABLES_H\n\n#include <stdint.h>\n\n")
    emit(('#define UCD_VERSION "%s"\n'):format(version))
    emit(("#define UCD_BLOCK %d\n#define UCD_SEQUENCE 0x%X\n\n"):format(BLOCK, SEQUENCE))
    emit("typedef struct {\n    uint8_t width, ccc, decomposes;\n} ucd_props;\n\n")
    emit("typedef struct {\n    int32_t upper, lower, fold;\n} ucd_maps;\n\n")
    emit(("static const ucd_props ucd_props_records[%d] = {\n"):format(#props))
    for _, r in ipairs(props) do emit(("    {%d, %d, %d},\n"):format(r[1], r[2], r[3])) end
    emit("};\n\n")
    array(index_type(props1), "ucd_props_stage1", props1, 24)
    array(index_type(props2), "ucd_props_stage2", props2, 24)
    emit(("static const ucd_maps ucd_maps_records[%d] = {\n"):format(#maps))
    for _, r in ipairs(maps) do emit(("    {%d, %d, %d},\n"):format(r[1], r[2], r[3])) end
    emit("};\n\n")
    array(index_type(maps1), "ucd_maps_stage1", maps1, 24)
    array(index_type(maps2), "ucd_maps_stage2", maps2, 24)
    array("uint32_t", "ucd_decomposition_keys", decomposition_keys, 12)
    array("uint16_t", "ucd_decomposition_values", decomposition_values, 16)
    array("uint32_t", "ucd_sequences", sequences, 12)
    local keys, values = {}, {}
    for _, p in ipairs(pairs_) do
        table.insert(keys, ("0x%XULL"):format(p[1]))
        table.insert(values, ("0x%X"):format(p[2]))
    end
    array("uint64_t", "ucd_compose_keys", keys, 6)
    array("uint32_t", "ucd_compose_values", values, 8)
    emit("#endif\n")

    local content = table.concat(out)
    if os.isfile(output) and io.readfile(output) == content then
        return false
    end
    os.mkdir(path.directory(output))
    io.writefile(output, content)
    return true
end

-- Regenerates the tables when the UCD or this generator changed: the stamp
-- holds both sha256s, so a no-op build skips the generator.
function update(dep)
    local root = os.projectdir()
    local ucd = path.join(root, dep.dest)
    local output = path.join(root, "src/std/utf8/deps/unicode/tables.h")
    local stamp = path.join(root, "build/deps/unicode.stamp")
    local key = dep.sha256 .. " " .. hash.sha256(path.join(root, "scripts/xmake/unicode.lua"))
    if os.isfile(output) and os.isfile(stamp) and io.readfile(stamp):trim() == key then
        return
    end
    print("luna: generating the Unicode %s tables", dep.version)
    generate(ucd, output, dep.version)
    io.writefile(stamp, key .. "\n")
end
