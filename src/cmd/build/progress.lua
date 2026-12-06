-- The progress of `luna build` (internals/specs/build-output.md): steps that finish and stay above, and on a
-- terminal one live line below them (a moon that fills, a bar, the percentage and the step that runs).
-- The frames are pure functions of their arguments (tests/build/unit/progress_test.lua): the reporter only
-- decides what to write and when.
local tty = require("@std.tty")

local progress = {}

local MOONS = { "○", "◔", "◑", "◕", "●" }
local BAR = 24
local NAME = 10

-- The styles of the output (the depth is given by whoever draws).
local STYLES = {
  title = { bold = true },
  dim = { dim = true },
  ok = { fg = "green" },
  moon = { fg = "yellow" },
  bar = { fg = "yellow" },
  summary = { bold = true },
}

local function paint(text, style, depth)
  if depth == 0 then return text end
  return tty.style(text, { fg = STYLES[style].fg, bold = STYLES[style].bold, dim = STYLES[style].dim, depth = depth })
end

---The moon of a fraction (0 to 1): ○ ◔ ◑ ◕ ●.
---@param fraction number
---@return string moon
function progress.moon(fraction)
  fraction = math.max(0, math.min(1, fraction))
  return MOONS[math.floor(fraction * 4 + 0.5) + 1]
end

---A bar of `width` cells: `━` for what is done, `╸` for the edge and `─` for what is left.
---@param fraction number 0 to 1
---@param width integer
---@return string bar
function progress.bar(fraction, width)
  fraction = math.max(0, math.min(1, fraction))
  if fraction >= 1 then return ("━"):rep(width) end
  local done = math.floor(fraction * width)
  return ("━"):rep(done) .. "╸" .. ("─"):rep(width - done - 1)
end

---The text cut to `columns` columns (one for each character), with `…` when it was longer.
---@param text string
---@param columns integer
---@return string fitted
function progress.fit(text, columns)
  local width = tty.width(text)
  if not width or width <= columns then return text end
  local kept, count = {}, 0
  for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if count + 1 >= columns then break end
    kept[#kept + 1] = char
    count = count + 1
  end
  return table.concat(kept) .. "…"
end

---The fraction of the whole build: the steps before `index` are done, and `within` of the one at `index`.
---@param weights number[] the weight of each step, in order
---@param index integer the step that runs (#weights + 1: all done)
---@param within? number how much of that step is done, 0 to 1
---@return number fraction
function progress.fraction(weights, index, within)
  local total, done = 0, 0
  for i, weight in ipairs(weights) do
    total = total + weight
    if i < index then
      done = done + weight
    elseif i == index then
      done = done + weight * math.max(0, math.min(1, within or 0))
    end
  end
  return total > 0 and done / total or 1
end

---The live line: moon, bar, percentage and what runs. `width` is the terminal's columns.
---@param fraction number 0 to 1
---@param label string what runs, as `compile @std.json`
---@param width integer
---@param depth integer color depth (0 for none)
---@return string line
function progress.live_line(fraction, label, width, depth)
  local percent = math.floor(math.max(0, math.min(1, fraction)) * 100 + 0.5)
  -- "  ◑ " + bar + " 100%" + "  " + label, never reaching the last column (a line that wraps cannot be wiped).
  local avail = math.max(0, width - 1)
  local bar = BAR
  local room = avail - (4 + bar + 5 + 2)
  if room < 12 then
    -- A narrow terminal loses the bar before the label, and the label before it wraps.
    bar = math.max(4, math.min(BAR, avail - (4 + 5 + 2 + 12)))
    room = avail - (4 + bar + 5 + 2)
    if room < 4 then
      room = 0
      bar = math.max(4, math.min(BAR, avail - (4 + 5)))
    end
  end
  local line = ("  %s %s %s"):format(paint(progress.moon(fraction), "moon", depth),
    paint(progress.bar(fraction, bar), "bar", depth), paint(("%3d%%"):format(percent), "dim", depth))
  if room > 0 then line = line .. "  " .. progress.fit(label, room) end
  return line
end

---Is the terminal wide enough for a live line? (below this the steps print as plain lines)
---@param width integer?
---@return boolean
function progress.fits(width)
  return type(width) == "number" and width >= 20
end

---A finished step: `  ✓ name        detail`.
---@param name string
---@param detail? string
---@param name_width? integer
---@param depth integer
---@return string line
function progress.step_line(name, detail, name_width, depth)
  local line = ("  %s %s"):format(paint("✓", "ok", depth), name)
  if detail and detail ~= "" then
    local pad = (" "):rep(math.max(0, (name_width or NAME) - (tty.width(name) or #name)))
    line = line .. pad .. "  " .. paint(detail, "dim", depth)
  end
  return line
end

---The line that opens a build: `☾ luna build  orbit 0.3.0 · speed · 3 targets`.
---@param what string
---@param depth integer
---@return string line
function progress.header(what, depth)
  return paint("☾ luna build", "title", depth) .. "  " .. paint(what, "dim", depth)
end

---The closing line: `● built orbit 0.3.0 in 2.6 s`.
---@param text string
---@param depth integer
---@return string line
function progress.closing(text, depth)
  return paint("●", "moon", depth) .. " " .. paint(text, "summary", depth)
end

---The binaries under the closing line, their sizes in a column.
---@param files {path: string, size: string}[]
---@param depth integer
---@return string[] lines
function progress.files(files, depth)
  local wide = 0
  for _, file in ipairs(files) do wide = math.max(wide, #file.path) end
  local lines = {}
  for _, file in ipairs(files) do
    lines[#lines + 1] = ("  %s%s   %s"):format(file.path, (" "):rep(wide - #file.path), paint(file.size, "dim", depth))
  end
  return lines
end

-- The reporter ------------------------------------------------------------------------------------------

local Reporter = {}
Reporter.__index = Reporter

local current

---Makes the reporter. `live` draws the live line (a terminal with colors); without it, finished steps are
---plain lines. `quiet` writes nothing.
---@param options {out?: file*, live?: boolean, depth?: integer, width?: integer, quiet?: boolean, plan: {id: string, name: string, weight: number}[]}
---@return table reporter
function progress.new(options)
  local self = setmetatable({
    out = options.out or io.stdout,
    live = options.live and not options.quiet,
    depth = options.depth or 0,
    width = options.width or 80,
    quiet = options.quiet,
    steps = {},
    weights = {},
    index = {},
    position = 1,
    within = 0,
    label = nil,
    drawn = false,
    name_width = NAME,
  }, Reporter)
  for i, step in ipairs(options.plan) do
    self.steps[i] = step
    self.weights[i] = step.weight
    self.index[step.id] = i
    self.name_width = math.max(self.name_width, tty.width(step.name) or #step.name)
  end
  if self.live then current = self end
  return self
end

---Ends the live line of the reporter that draws one, so that something else can print (an error, a warning).
function progress.interrupt()
  if current then current:suspend() end
end

local function write(self, ...)
  self.out:write(...)
  self.out:flush()
end

---Wipes the live line (it comes back with the next update).
function Reporter:suspend()
  if self.drawn then
    write(self, "\r\27[2K")
    self.drawn = false
  end
end

local function redraw(self)
  if not self.live or not self.label then return end
  local fraction = progress.fraction(self.weights, self.position, self.within)
  write(self, "\r\27[2K", progress.live_line(fraction, self.label, self.width, self.depth))
  self.drawn = true
end

---Prints a line (above the live line).
---@param text string
function Reporter:line(text)
  if self.quiet then return end
  self:suspend()
  write(self, text, "\n")
  redraw(self)
end

---The step `id` starts: `label` says what it works on.
---@param id string
---@param label string
function Reporter:start(id, label)
  self.position = self.index[id] or self.position
  self.within = 0
  self.label = label
  redraw(self)
end

---What the running step works on, and how much of it is done (0 to 1).
---@param label string
---@param within? number
function Reporter:work(label, within)
  self.label = label
  if within then self.within = within end
  redraw(self)
end

---The step `id` is done: it stays above with its detail.
---@param id string
---@param detail? string
function Reporter:done(id, detail)
  local step = self.steps[self.index[id]]
  self.position = (self.index[id] or self.position) + 1
  self.within = 0
  self.label = nil
  if self.quiet then return end
  self:suspend()
  write(self, progress.step_line(step and step.name or id, detail, self.name_width, self.depth), "\n")
  if self.steps[self.position] then self.label = self.steps[self.position].name end
  redraw(self)
end

---Wipes the live line and moves to a new one: the build is interrupted (a signal, an error nobody caught).
function Reporter:abort()
  if self.drawn then
    write(self, "\r\27[2K\n")
    self.drawn = false
  end
  self.label = nil
end

-- The signals that end a build from the terminal: the live line is closed first, then the signal takes its
-- course (luna ends by it, as without the handler).
local GUARDED = { "INT", "TERM", "HUP" }

---Installs the handlers that close the live line when a signal ends the build; `close` puts back what they replaced.
function Reporter:guard()
  if not self.live or self.guarded then return end
  local signal = require("@std.signal")
  self.guarded = {}
  for _, name in ipairs(GUARDED) do
    self.guarded[name] = signal.on(name, function()
      self:abort()
      signal.default(name)
      signal.raise(name)
    end)
  end
end

---Closes the live line of the reporter that draws one (an error is going to end the build).
function progress.abort()
  if current then current:abort() end
end

---Ends the live line for good (the build is over or has failed).
function Reporter:close()
  self:suspend()
  self.label = nil
  if self.guarded then
    local signal = require("@std.signal")
    for name, previous in pairs(self.guarded) do signal.restore(name, previous) end
    self.guarded = nil
  end
  if current == self then current = nil end
end

-- What each kind of step cost the last time, in seconds, kept in luna's cache: the percentage weights the
-- steps by it.
local DEFAULT_COSTS = { ["build.lua"] = 3, resolve = 0.5, compile = 8, link = 1.5 }
local CEILING = 3600
local FLOOR = 0.05

---The weight of a kind of step: what it cost before, or a guess.
---@param costs table? the saved costs
---@param kind string
---@return number weight
function progress.weight(costs, kind)
  local value = costs and costs[kind]
  if type(value) == "number" and value == value and value > 0 and value <= CEILING then return math.max(value, FLOOR) end
  return DEFAULT_COSTS[kind] or 1
end

---The costs file as text: `return {["compile"]=8.25,...}`, the kinds of step and their seconds.
---@param costs table<string, number>
---@return string
function progress.encode_costs(costs)
  local names = {}
  for kind in pairs(costs) do names[#names + 1] = kind end
  table.sort(names)
  local out = {}
  for _, kind in ipairs(names) do out[#out + 1] = ("[%q]=%.6g,"):format(kind, costs[kind]) end
  return "return {" .. table.concat(out) .. "}\n"
end

---The costs a file holds, read as data and never run: only `["kind"]=seconds,` entries of a known kind,
---with a finite number in (0, 3600]; anything else (code, another shape) is the file not being there.
---@param text string?
---@return table<string, number>? costs nil when the text is not a costs file
function progress.decode_costs(text)
  if type(text) ~= "string" or #text > 4096 then return nil end
  local body = text:match("^return {(.*)}%s*$")
  if not body then return nil end
  local costs, at = {}, 1
  while at <= #body do
    local kind, number, stop = body:match('^%["([%w%.]+)"%]=([%d%.eE%+%-]+),()', at)
    if not kind then return nil end
    local value = tonumber(number)
    if DEFAULT_COSTS[kind] and value and value == value and value > 0 and value <= CEILING then costs[kind] = value end
    at = stop
  end
  return costs
end

---The costs after a build: the old ones and the new, half and half.
---@param costs table? the saved costs
---@param measured table<string, number> seconds for each kind of step (the longest of its steps)
---@return table costs
function progress.merge(costs, measured)
  local merged = {}
  for kind, value in pairs(costs or {}) do
    if type(value) == "number" and value == value and value > 0 and value <= CEILING then merged[kind] = value end
  end
  for kind, seconds in pairs(measured) do
    local old = merged[kind]
    seconds = math.min(seconds, CEILING)
    merged[kind] = old and (old + seconds) / 2 or seconds
  end
  return merged
end

return progress
