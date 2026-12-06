-- Tests that compare luna's own messages (English in the code) need the English text, whatever
-- language the shell that runs them has: `dofile("tests/lib/english.lua")` first thing in the file, before
-- it requires any `luna.cmd.*` module. The translator picks its language when it loads, and `luna test`'s
-- own child has loaded it already, so this sets LUNA_LANG and makes the modules load again.
require("@std.env").set("LUNA_LANG", "en")
for name in pairs(package.loaded) do
  if name:find("^luna%.cmd%.") then package.loaded[name] = nil end
end
return true
