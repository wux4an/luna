-- xmake l scripts/ci/gen0_current.lua: exit 0 when build/gen0 was built from the current inputs
-- (scripts/xmake/gen0.lua `current`), so CI can skip gen 0's image.
import("gen0", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
if gen0.current() then
  print("gen 0 is current")
  os.exit(0)
end
print("gen 0 is not current")
os.exit(1)
