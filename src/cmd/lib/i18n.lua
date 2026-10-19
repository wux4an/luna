-- luna's language (docs/specs/std-i18n.md): LUNA_LANG when it is set
-- (`LUNA_LANG=es luna build`), else the system's locale (LC_ALL,
-- LC_MESSAGES, LANG). Returns the translator every message luna prints
-- about itself goes through, `t("…")` with the English in the code; the
-- translations are src/i18n/<lang>.lua (luna.i18n.<lang>).
local i18n = require("@std.i18n")

local LANGUAGES = {"es", "pt", "fr", "it", "ro", "ca"}

local catalogs = {}
for _, lang in ipairs(LANGUAGES) do
    catalogs[lang] = require("luna.i18n." .. lang)
end

local chosen = os.getenv("LUNA_LANG")
return i18n.new(catalogs, {locale = (chosen and chosen ~= "") and {chosen} or i18n.locale()})
