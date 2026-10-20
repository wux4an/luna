-- `luna --explain <code|name>` (docs/specs/luna-lint.md): what an error,
-- warning or lint means, why, an example and its fix, from the registry
-- (luna.cmd.diagnostics.codes), as `rustc --explain` does. A flag of the
-- app (src/cmd/cmd.lua): alone (`luna --explain E0103`) it is handled
-- before @std.cli asks for a command.
local codes = require("luna.cmd.diagnostics.codes")
local t = require("luna.cmd.lib.i18n")

-- The band of the code (red for errors, yellow for warnings, magenta for
-- lints), its name and its summary.
-- A code's summary, and why it is retired when it is.
local function summary_of(entry)
    return entry.summary .. (entry.retired and " (retired: " .. entry.retired .. ")" or "")
end

local BANDS = {error = "red", warning = "yellow", lint = "magenta"}
local function heading(entry, depth, width)
    local color = require("@std.color")
    -- Black on the band: a terminal's red, yellow or magenta may be light
    -- or dark, and black reads on both (white does not on a light one).
    local summary = require("luna.cmd.lib.markdown").render(summary_of(entry), {margin = 2, width = width, depth = depth})
    return "  " .. color.paint(" " .. entry.code .. " ", {fg = "black", bg = BANDS[entry.kind], bold = true}, depth)
        .. " " .. color.paint(entry.name, {bold = true}, depth)
        .. (entry.group and color.paint(" (" .. entry.group .. ", " .. (entry.level or "") .. ")", {dim = true}, depth) or "")
        .. "\n" .. summary:gsub("\n$", "")
end

-- Writes the explanation of `key` to `out` -> exit code (2: unknown code).
return function(key, out, err)
    local entry = codes.get(key)
    if not entry then
        local hint = codes.suggest(key)
        err:write("luna: ", t("unknown code {code}{hint}", {code = key,
            hint = hint and t(" (did you mean {name}?)", {name = hint}) or ""}), "\n")
        return 2
    end
    local tty = require("@std.tty")
    if not tty.is_terminal(out) then
        -- Piped or redirected: the Markdown itself, as rustc --explain.
        out:write(("%s %s: %s\n\n%s"):format(entry.code, entry.name, summary_of(entry), entry.explain))
        return 0
    end
    local columns = tty.size(out)
    local width = math.min(columns and columns > 0 and columns or 80, 100)
    out:write(heading(entry, tty.colors(out), width), "\n\n")
    out:write(require("luna.cmd.lib.markdown").render(entry.explain, {width = width, depth = tty.colors(out)}))
    return 0
end
