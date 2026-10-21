-- luna's language (docs/specs/std-i18n.md): LUNA_LANG when it is set
-- (`LUNA_LANG=es luna build`), else the system's locale (LC_ALL,
-- LC_MESSAGES, LANG). Returns the translator every message luna prints
-- about itself goes through, `t("…")` with the English in the code; the
-- translations are src/i18n/<lang>.lua (luna.i18n.<lang>).
local i18n = require("@std.i18n")

-- Every embedded catalog (src/i18n/<lang>.lua): a language is added by
-- adding its file.
local catalogs = {}
for name in pairs(package.preload) do
  local lang = name:match("^luna%.i18n%.([%w%-_]+)$")
  if lang then catalogs[lang] = require(name) end
end

local chosen = os.getenv("LUNA_LANG")
return i18n.new(catalogs, { locale = (chosen and chosen ~= "") and { chosen } or i18n.locale() })
