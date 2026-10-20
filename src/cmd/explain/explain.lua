-- `luna --explain <code|name>` (docs/specs/luna-lint.md): what an error,
-- warning or lint means, why, an example and its fix, from the registry
-- (luna.cmd.diagnostics.codes), as `rustc --explain` does. A flag of the
-- app (src/cmd/cmd.lua): alone (`luna --explain E0103`) it is handled
-- before @std.cli asks for a command.
local codes = require("luna.cmd.diagnostics.codes")
local t = require("luna.cmd.lib.i18n")

-- Writes the explanation of `key` to `out` -> exit code (2: unknown code).
return function(key, out, err)
    local entry = codes.get(key)
    if not entry then
        local hint = codes.suggest(key)
        err:write("luna: ", t("unknown code {code}{hint}", {code = key,
            hint = hint and t(" (did you mean {name}?)", {name = hint}) or ""}), "\n")
        return 2
    end
    out:write(("%s %s: %s\n\n%s"):format(entry.code, entry.name, entry.summary, entry.explain))
    return 0
end
