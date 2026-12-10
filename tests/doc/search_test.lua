-- luna doc's search index (luna.cmd.doc.site.search_files): what the
-- site's script searches. luna runs no JavaScript, so this checks the
-- data the script reads: the entries, their links, signatures, aliases,
-- the guides' sections, the words, the split and the ranking rules.
local fs = require("@std.fs")
local json = require("@std.json")
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local site = require("luna.cmd.doc.site")
local config = require("luna.cmd.lib.config")

local DIR = require("luna.internal").prefix() .. "/lib/luna/doc"
local PROJECT = "tests/doc/fixtures/project"

local function build()
  local root = assert(config.find(PROJECT))
  local m = assert(model.build({ project = assert(config.load(root)) }))
  return site.build(m, {
    title = "greeter", dir = DIR, root = root, guides = assert(fs.realpath(PROJECT .. "/docs")),
  }).files
end

-- The values an index file assigns (`lunaSearch.<key> = <json>;`).
local function read(js)
  local out = {}
  for key, value in js:gmatch("lunaSearch%.([%w_]+) = (.-);\n") do out[key] = json.decode(value) end
  for letter, value in js:gmatch('lunaSearch%.words%["([^"]+)"%] = (.-);\n') do out[letter] = json.decode(value) end
  return out
end

local function by_name(entries)
  local out = {}
  for _, e in ipairs(entries) do
    out[e.n] = out[e.n] or {}
    table.insert(out[e.n], e)
  end
  return out
end

test("one entry per module, item, type and guide section, each linked to its page", function()
  local files = build()
  local index = read(assert(files["_luna/search/index.js"]))
  local names = by_name(index.entries)
  for _, name in ipairs({ "greet", "greet.hello", "greet.default", "User", "User.new", "User:greeting", "Person.name",
    "src/main.lua", "Getting started", "Tips" }) do
    test.ok(names[name], name)
  end
  test.eq(names["greet"][1].k, "module")
  test.eq(names["greet.hello"][1].k, "function")
  test.eq(names["User:greeting"][1].k, "method")
  test.eq(names["User"][1].k, "class")
  test.eq(names["src/main.lua"][1].k, "program")
  for _, e in ipairs(index.entries) do
    local page, anchor = e.h:match("^([^#]*)#?(.*)$")
    test.ok(files[page], e.n .. ": " .. e.h)
    if anchor ~= "" then test.ok(files[page]:find('id="' .. anchor .. '"', 1, true), e.n .. ": " .. e.h) end
  end
end)

test("functions carry their types by polarity; aliases and deprecation are kept", function()
  local names = by_name(read(build()["_luna/search/index.js"]).entries)
  local new = names["User.new"][1]
  test.eq(new.i, { "string", "integer" })
  test.eq(new.o, { "User" })
  test.eq(names["User:greeting"][1].i, {})
  test.eq(names["greet.hello"][1].i, { "string", '"en"|"es"?' })
  test.eq(names["User.new"][1].o, { "User" })
  test.eq(names["greet.hello"][1].w, { "salute", "hi" })
  test.eq(names["User:hi"][1].d, 1)
  test.eq(names["greet.hello"][1].d, nil)
end)

test("a guide is found by its sections: a heading once, its text in the words", function()
  local index = read(build()["_luna/search/index.js"])
  local names = by_name(index.entries)
  test.eq(#names["Getting started"], 1)
  test.ok(names["Getting started"][1].h:match("^guide%.intro%.html"))
  local id
  for i, e in ipairs(index.entries) do
    if e.n == "Getting started" then id = i - 1 end
  end
  local found = false
  for word, ids in pairs(index.words.g or {}) do
    for _, x in ipairs(ids) do
      if x == id and word == "getting" then found = true end
    end
  end
  test.ok(found, "the section's words point at it")
end)

test("the words are in the index, or split by first letter past the rules' size", function()
  local small = site.search_files({ { n = "a.read", k = "function", h = "a.html#a.read", s = "", x = "Reads a file." } },
    {}, { kinds = {}, none = "" })
  local index = read(small["search/index.js"])
  test.eq(index.parts, {})
  test.eq(index.words.r.reads, { 0 })
  test.eq(index.words.f.file, { 0 })

  local entries, text = {}, {}
  for i = 1, 400 do text[i] = "word" .. i .. " zeta" .. i .. " \195\169cole" .. i .. " \226\130\172uro" .. i end
  for i = 1, 40 do entries[i] = { n = "m.f" .. i, k = "function", h = "m.html", s = "", x = table.concat(text, " ") } end
  local big = site.search_files(entries, {}, { kinds = {}, none = "" })
  index = read(big["search/index.js"])
  test.eq(index.parts, { "w", "z", "\195\169", "\226\130\172" })
  test.eq(index.words, {})
  -- (a part's file is named by the hex of its letter's code point: ASCII, for the hosts that refuse any other name)
  test.ok(big["search/words-77.js"] and big["search/words-7a.js"])
  test.ok(big["search/words-e9.js"] and big["search/words-20ac.js"])
  test.eq(#read(big["search/words-7a.js"]).z.zeta1, 40)
  test.eq(#read(big["search/words-e9.js"])["\195\169"]["\195\169cole1"], 40)
  for name in pairs(big) do test.ok(not name:find("[^%w%._/%-]"), "an ASCII file name: " .. name) end
  test.ok(#big["search/index.js"] < site.search_rules.split, "the entries stay small")
end)

test("the ranking: names before aliases before text, exact before prefix before substring", function()
  local R = site.search_rules
  test.eq(read(build()["_luna/search/index.js"]).rules, R)
  test.ok(R.exact > R.prefix and R.prefix > R.segments and R.segments > R.substring)
  test.ok(R.substring < R.keyword and R.keyword < R.prefix, "an alias ranks between a prefix and a substring")
  test.ok(R.summary > R.text and R.text > 0)
  test.ok(R.signature > R.keyword and R.near > 0 and R.near < 1)
  test.ok(R.module < R.text and R.length < R.module, "ties only")
end)
