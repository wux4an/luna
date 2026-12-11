-- luna --llms (internals/specs/luna-cli.md, decision 7): the primer for AI agents. It is plain text, so
-- these tests are what keeps it true: every command, flag and module it names exists, and it lists every
-- module of @std.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function luna(argv, vars)
  local cmd = { LUNA }
  for _, a in ipairs(argv) do cmd[#cmd + 1] = a end
  local environment = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }
  for k, v in pairs(vars or {}) do environment[k] = v end
  return assert(process.run(cmd, { env = environment, clear_env = true }))
end

local primer = luna({ "--llms" })

-- The commands luna's help lists, with the help of each one (English).
local function commands()
  local set = {}
  local section
  for line in luna({ "--help" }).stdout:gmatch("[^\n]+") do
    if line:match("^%S") then
      section = line
    elseif section and (section:match("^Commands:") or section:match("^Drop%-in tools")) then
      local name = line:match("^  (%S+)")
      if name then set[name] = true end
    end
  end
  return set
end

-- What is between backticks, and the lines of the fenced blocks.
local function code_pieces(text)
  local pieces = {}
  local fenced = false
  for line in text:gmatch("[^\n]*") do
    if line:match("^```") then
      fenced = not fenced
    elseif fenced then
      pieces[#pieces + 1] = line
    else
      for piece in line:gmatch("`([^`]+)`") do pieces[#pieces + 1] = piece end
    end
  end
  return pieces
end

test("luna --llms exits 0 and prints Markdown on stdout", function()
  test.eq(primer.code, 0)
  test.eq(primer.stderr, "")
  test.ok(primer.stdout:find("^# luna"), "starts with a heading")
  for _, heading in ipairs({ "What luna is", "Projects", "Reading the documentation", "@std essentials",
    "The modules of @std", "Gotchas", "Workflow" }) do
    test.ok(primer.stdout:find("\n## " .. heading, 1, true), heading)
  end
  local fences = 0
  for _ in primer.stdout:gmatch("\n```") do fences = fences + 1 end
  test.eq(fences % 2, 0, "every code block is closed")
  local lines = select(2, primer.stdout:gsub("\n", "\n"))
  test.ok(lines > 150 and lines < 400, "an agent can read it in one go: " .. lines .. " lines")
end)

test("the primer is English whatever the language", function()
  test.eq(luna({ "--llms" }, { LUNA_LANG = "es" }).stdout, primer.stdout)
end)

test("every luna command it mentions is a real command", function()
  local real = commands()
  test.ok(real.run and real.doc and real.cc, "the help was read")
  local seen = 0
  for _, piece in ipairs(code_pieces(primer.stdout)) do
    for word in piece:gmatch("luna%s+([^%s`|]+)") do
      -- Flags (luna --tour), arguments of a placeholder (luna <command>) and prose are not commands.
      if word:match("^[a-z][a-z+]*$") then
        seen = seen + 1
        test.ok(real[word], "luna " .. word .. " is not a command (in `" .. piece .. "`)")
      end
    end
  end
  test.ok(seen > 15, "it names commands: " .. seen)
end)

test("every flag it mentions exists in some help", function()
  local helps = { luna({ "--help" }).stdout }
  for name in pairs(commands()) do
    if name ~= "help" and name ~= "completion" and name ~= "version" then
      helps[#helps + 1] = luna({ name, "--help" }).stdout
    end
  end
  -- the commands of a group (luna bridge serve --help)
  for _, sub in ipairs({ "init", "serve", "add", "bundle" }) do
    helps[#helps + 1] = luna({ "bridge", sub, "--help" }).stdout
  end
  local all = table.concat(helps, "\n")
  local seen = 0
  for _, piece in ipairs(code_pieces(primer.stdout)) do
    for flag in piece:gmatch("%f[%w-](%-%-?[%a][%w-]*)") do
      -- A table of a Lua command line or the LuaLS annotation `---@x` is not a flag.
      if not piece:match("^%-%-%-") and flag ~= "--" then
        seen = seen + 1
        test.ok(all:find(flag, 1, true), flag .. " is in no help (in `" .. piece .. "`)")
      end
    end
  end
  test.ok(seen > 20, "it names flags: " .. seen)
end)

-- The modules of @std from the sources: `src/std/<name>/<name>.lua` and its submodules (the tests run from
-- the repository's root).
local function modules()
  local list = {}
  for _, name in ipairs(assert(fs.list("src/std"))) do
    if fs.is_file("src/std/" .. name .. "/" .. name .. ".lua") then
      list[#list + 1] = "@std." .. name
      for _, file in ipairs(assert(fs.list("src/std/" .. name))) do
        local sub = file:match("^(.+)%.lua$")
        if sub and sub ~= name and not sub:match("_env$") then list[#list + 1] = "@std." .. name .. "." .. sub end
      end
    end
  end
  return list
end

test("it lists every @std module with its summary", function()
  local all = modules()
  test.ok(#all > 60, "the modules were found: " .. #all)
  for _, name in ipairs(all) do
    test.ok(primer.stdout:find("\n- `" .. name .. "` - %S"), name .. " is not listed with a summary")
  end
  local listed = 0
  for _ in primer.stdout:gmatch("\n%- `@std%.[%w_.]+` %- ") do listed = listed + 1 end
  test.eq(listed, #all, "nothing else is listed")
end)

test("every @std name it mentions starts with a real module", function()
  local real = {}
  for _, name in ipairs(modules()) do real[name] = true end
  local seen = 0
  for name in primer.stdout:gmatch("@std%.([%a_][%w_.]*)") do
    local first = name:match("^[%w_]+")
    seen = seen + 1
    test.ok(real["@std." .. first], "@std." .. name .. ": no module " .. first)
  end
  test.ok(seen > 60, "it names modules: " .. seen)
end)

test("luna --help lists --llms next to --explain and --tour", function()
  local help = luna({ "--help" }).stdout
  test.ok(help:find("\n  --llms ", 1, true), help)
  test.ok(help:find("a primer for AI agents", 1, true), help)
  test.eq(luna({ "build", "--llms" }).code, 2, "luna's flag, not a command's")
  test.ok(not luna({ "build", "--help" }).stdout:find("--llms", 1, true))
end)

-- An installed luna has no src/std: it reads LuaLS's library, where @std.build is `@luna/build.lua` (the editor
-- gives it to the build script alone). It must be listed there too, as it is from the sources.
test("from an installed library it lists @std.build, which lives under @luna", function()
  local dir = assert(fs.temp_dir())
  assert(fs.mkdir(dir .. "/@std", { parents = true }))
  assert(fs.mkdir(dir .. "/@luna", { parents = true }))
  assert(fs.write(dir .. "/@std/fs.lua", "---The files.\n---@meta\nreturn {}\n"))
  assert(fs.write(dir .. "/@std/zed.lua", "---Zed things.\n---@meta\nreturn {}\n"))
  assert(fs.write(dir .. "/@luna/build.lua", "---What a project needs before it builds.\n---@meta\nreturn {}\n"))
  local names = {}
  for _, m in ipairs(require("luna.cmd.llms").modules(dir)) do names[#names + 1] = m.name .. "=" .. m.summary end
  fs.remove(dir, { recursive = true })
  test.eq(names, { "@std.build=What a project needs before it builds.", "@std.fs=The files.", "@std.zed=Zed things." })
end)

test("it says what each system lacks truthfully: nothing is refused with E0413 today", function()
  local platforms = require("luna.cmd.build.platforms")
  for system, list in pairs(platforms.UNSUPPORTED) do
    test.eq(next(list), nil, system .. " refuses modules, so the primer's target paragraph must name them")
  end
  test.ok(not primer.stdout:find("lack the", 1, true), "no stale claim about missing modules")
end)
