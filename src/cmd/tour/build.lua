-- The site of `luna --tour` (internals/specs/luna-doc.md, decision 46): luna's guides
-- (docs/) and the reference of @std, titled "luna". Run by xmake after luna
-- and LuaLS are built (scripts/tour.lua), into `lib/luna/docs/`; it writes a
-- temporary directory first and renames it, so a failed build leaves no
-- half of a site.
local fs = require("@std.fs")
local ui = require("luna.cmd.lib.ui")

---Builds the site into `dest` (replacing what is there).
---@param dest string
---@param opts? {plain?: boolean, deploy?: boolean, level?: integer} `plain`: every file as it is (a site for any static host); `deploy`: that, with the reference written once (internals/specs/tour-deploy.md)
---@return integer pages
return function(dest, opts)
  opts = opts or {}
  local model = require("luna.cmd.doc.model")
  local internal = require("luna.internal")
  local prefix = internal.prefix()
  local guides = prefix .. "/docs"
  if not model.std_source() or not fs.is_dir(guides) then
    ui.fail("tour", "the tour is built in luna's own tree (src/std and docs/ next to luna)", "E0001")
  end
  local std, err, code = model.std()
  if not std then ui.fail("tour", err, code) end
  std.private = false
  dest = fs.absolute(dest) or dest
  local tmp = dest .. ".tmp-" .. tostring(require("@std.env").pid())
  fs.remove(tmp, { recursive = true })
  -- (luna.cmd.native is the app's: the version is what `luna version` says.)
  local said = require("@std.process").run({ internal.self_exe(), "version" })
  local version = said and said.stdout:match("^luna (%S+)") or "?"
  local pages = require("luna.cmd.doc.write")(std, tmp, {
    title = "luna",
    version = "luna " .. version,
    dir = prefix .. "/lib/luna/doc",
    root = std.root,
    guides = guides,
    std = std,
    language = "en",
    -- What is the same in every language is written once (decision 47).
    share = true,
    deploy = opts.deploy,
    compress = not opts.plain and not opts.deploy and {
      format = "br",
      level = opts.level or 10,
      -- The English Markdown and llms*.txt of the root stay readable on
      -- disk: `luna --llms` points agents at them.
      keep = function(path) return not path:find("/", 1, true) and (path:match("%.md$") or path:match("^llms.*%.txt$")) end,
    } or nil,
  })
  -- The new site in place: the old one is moved aside first, and removed
  -- only when the new one is there.
  local old = dest .. ".old-" .. tostring(require("@std.env").pid())
  if fs.exists(dest) then assert(fs.rename(dest, old)) end
  local ok, why = fs.rename(tmp, dest)
  if not ok then
    if fs.exists(old) then fs.rename(old, dest) end
    fs.remove(tmp, { recursive = true })
    ui.fail("tour", why, "E0001")
  end
  fs.remove(old, { recursive = true })
  return pages
end
