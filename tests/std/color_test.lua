-- @std.color (docs/specs/std-color.md), and tty.background: from
-- COLORFGBG, and asked to a pseudo-terminal (tests/std/tty_data/pty_helper.c)
-- that writes the terminal's answer as input.
local color = require("@std.color")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local tty = require("@std.tty")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function hex(value) return assert(color.parse(value)):hex() end

test.describe("values", function()
    test.each({
        {name = "#rrggbb", value = "#FF8700", hex = "#ff8700"},
        {name = "#rgb", value = "#fa0", hex = "#ffaa00"},
        {name = "rgb()", value = "rgb(255, 135, 0)", hex = "#ff8700"},
        {name = "hsl()", value = "hsl(32, 100%, 50%)", hex = "#ff8800"},
        {name = "a terminal index", value = 208, hex = "#ff8700"},
        {name = "a gray of the ramp", value = 245, hex = "#8a8a8a"},
        {name = "a terminal name (xterm's value)", value = "red", hex = "#cd0000"},
        {name = "a bright terminal name", value = "bright_blue", hex = "#5c5cff"},
        {name = "a CSS name", value = "orange", hex = "#ffa500"},
        {name = "a color", value = color.rgb(1, 2, 3), hex = "#010203"},
    }, function(case)
        test.eq(hex(case.value), case.hex)
    end)

    test("invalid values", function()
        for _, value in ipairs({"nope", "#12345", "rgb(300, 0, 0)", "hsl(0, 200%, 50%)", 256, 1.5, {}}) do
            local c, message, code = color.parse(value)
            test.eq({c, code}, {nil, "invalid"})
            assert(message:find("color.parse: invalid color", 1, true), message)
        end
    end)

    test("forms: rgb and hsl, and back", function()
        local c = assert(color.parse("#ff8700"))
        test.eq({c:rgb()}, {255, 135, 0})
        local h, s, l = c:hsl()
        assert(math.abs(h - 31.76) < 0.01 and s == 1 and l == 0.5, ("%g %g %g"):format(h, s, l))
        for _, value in ipairs({"#ff8700", "#123456", "#808080", "#00ffcc", "#7f5af0"}) do
            test.eq(color.hsl(assert(color.parse(value)):hsl()):hex(), value)
        end
        test.eq(tostring(c), "#ff8700")
        test.ok(c == color.rgb(255, 135, 0))
    end)

    test("changes", function()
        test.eq(color.parse("#000000"):lighten(0.2):hex(), "#333333")
        test.eq(color.parse("#ffffff"):darken(0.2):hex(), "#cccccc")
        test.eq(color.parse("#ff0000"):mix("#0000ff"):hex(), "#800080")
        test.eq(color.parse("#ff0000"):mix("#0000ff", 0):hex(), "#ff0000")
        test.eq(color.parse("#ff0000"):rotate(180):hex(), "#00ffff")
        test.eq(color.parse("#ff8700"):invert():hex(), "#0078ff")
        test.eq(color.parse("#ff0000"):grayscale():hex(), "#808080")
        test.eq(color.parse("#bf4040"):saturate(0.5):hex(), "#ff0000")
        test.eq(color.parse("#ff0000"):desaturate(1):hex(), "#808080")
        test.eq(color.parse("#ffffff"):lighten(0.5):hex(), "#ffffff") -- clamped
    end)

    test("luminance and WCAG contrast", function()
        test.eq({color.parse("#ffffff"):luminance(), color.parse("#000000"):luminance()}, {1, 0})
        test.eq(color.contrast("#000000", "#ffffff"), 21)
        local ratio = color.contrast("#ffffff", "#767676")
        assert(ratio > 4.53 and ratio < 4.55, ratio)
        test.eq(color.contrast("#767676", "#ffffff"), ratio)
        test.eq({color.parse("#333333"):is_dark(), color.parse("#eeeeee"):is_dark()}, {true, false})
    end)

    test("the nearest palette colors", function()
        test.eq({color.parse("#ff8700"):ansi256(), color.parse("#8a8a8a"):ansi256(), color.parse("#ff0000"):ansi16(),
                 color.parse("#000080"):ansi16()}, {208, 245, 9, 4})
    end)
end)

test.describe("painting", function()
    test("each depth, each kind of color", function()
        test.eq(color.paint("x", {fg = "red", bold = true}, 16), "\27[1;31mx\27[0m")
        test.eq(color.paint("x", {fg = "bright_red", bg = "blue"}, 256), "\27[91;44mx\27[0m")
        test.eq(color.paint("x", {fg = "#ff8700"}, 256), "\27[38;5;208mx\27[0m")
        test.eq(color.paint("x", {fg = "#ff8700"}, 16777216), "\27[38;2;255;135;0mx\27[0m")
        test.eq(color.paint("x", {fg = "orange"}, 16777216), "\27[38;2;255;165;0mx\27[0m")
        test.eq(color.paint("x", {fg = color.hsl(0, 1, 0.5)}, 16), "\27[91mx\27[0m")
        test.eq(color.paint("x", {bg = 245}, 16777216), "\27[48;5;245mx\27[0m")
        test.eq(color.paint("x", {fg = 245}, 16), "\27[90mx\27[0m")
        test.eq(color.paint("x", {fg = "red", italic = true}, 0), "x")
        test.eq(color.paint("x", {}, 16), "x")
        test.eq(color.paint("x", {fg = "red"}), "x") -- stdout is not a terminal here
    end)

    test("nested styles start again after the inner one", function()
        local inner = color.paint("b", {fg = "red"}, 16)
        test.eq(color.paint("a" .. inner .. "c", {bold = true}, 16), "\27[1ma\27[31mb\27[0m\27[1mc\27[0m")
    end)

    test("mistakes raise", function()
        test.raises(function() color.paint("x", {fg = "purpel"}, 16) end, "invalid color purpel")
        test.raises(function() color.paint("x", {colour = "red"}, 16) end, "unknown key 'colour'")
        test.raises(function() color.paint(1, {}) end, "string expected")
    end)
end)

test.describe("styles and themes", function()
    test("a style is a function; with, render, sgr", function()
        local heading = color.style({fg = "cyan", bold = true})
        test.eq(heading:render("Usage:", 16), "\27[1;36mUsage:\27[0m")
        test.eq(heading("Usage:"), "Usage:") -- stdout is not a terminal here
        test.eq(heading:with({fg = "yellow"}):render("x", 16), "\27[1;33mx\27[0m")
        test.eq(heading:render("x", 16), "\27[1;36mx\27[0m") -- unchanged by with
        test.eq({heading:sgr(16), heading:sgr(0)}, {"\27[1;36m", ""})
        test.eq(heading:render(42, 16), "\27[1;36m42\27[0m")
        test.raises(function() color.style({fg = "nope"}) end, "invalid color nope")
    end)

    test("themes from specs and styles", function()
        local muted = color.style({fg = 245, italic = true})
        local theme = color.theme({heading = {fg = "green", bold = true}, muted = muted})
        test.eq(theme.heading:render("Commands:", 16), "\27[1;32mCommands:\27[0m")
        test.eq(theme.muted, muted)
        test.eq(theme.muted:render("d", 256), "\27[3;38;5;245md\27[0m")
    end)

    test("the Go prototype's help, from a theme of a few lines", function()
        -- Escapes captured from the prototype's `luna --help` at 256 colors.
        local theme = color.theme({
            usage = {fg = "cyan", bold = true}, commands = {fg = "green", bold = true},
            command = {fg = "bright_blue"}, muted = {fg = 245, italic = true},
        })
        test.eq(theme.usage:render("Usage:", 256), "\27[1;36mUsage:\27[0m")
        test.eq(theme.commands:render("Commands:", 256), "\27[1;32mCommands:\27[0m")
        test.eq(theme.command:render("add", 256), "\27[94madd\27[0m")
        test.eq(theme.muted:render("Add a dependency to the project", 256),
                "\27[3;38;5;245mAdd a dependency to the project\27[0m")
    end)

    test("gradients", function()
        test.eq(color.gradient("ab", {"#ff0000", "#0000ff"}, 16777216), "\27[38;2;255;0;0ma\27[38;2;0;0;255mb\27[0m")
        test.eq(color.gradient("a b", {"#000000", "#ffffff", "#000000"}, 16777216),
                "\27[38;2;0;0;0ma \27[38;2;0;0;0mb\27[0m")
        test.eq(color.gradient("añb", {"#000000", "#ffffff"}, 256), "\27[38;5;16ma\27[38;5;244mñ\27[38;5;231mb\27[0m")
        test.eq(color.gradient("ab", {"red", "blue"}, 0), "ab")
        test.raises(function() color.gradient("ab", {"red"}) end, "at least two colors")
    end)
end)

test.describe("the terminal's background", function()
    test("COLORFGBG", function()
        test.eq({tty.background({env = {COLORFGBG = "15;0"}}), tty.background({env = {COLORFGBG = "0;15"}}),
                 tty.background({env = {COLORFGBG = "default;default;8"}}), tty.background({env = {}})},
                {"dark", "light", "dark", nil})
    end)

    test("adaptive colors follow it", function()
        local adaptive = color.adaptive({light = "#000000", dark = "#ffffff"})
        test.eq({adaptive:pick("light"), adaptive:pick("dark"), adaptive:pick(nil)}, {"#000000", "#ffffff", "#ffffff"})
        assert(env.set("COLORFGBG", "0;15"))
        tty.background({refresh = true})
        test.eq(color.paint("x", {fg = adaptive}, 16), "\27[30mx\27[0m")
        assert(env.set("COLORFGBG", "15;0"))
        tty.background({refresh = true})
        test.eq(color.paint("x", {fg = adaptive}, 16), "\27[97mx\27[0m")
        assert(env.unset("COLORFGBG"))
        tty.background({refresh = true})
        test.raises(function() color.adaptive({light = "red"}) end, "light and dark")
    end)

    test("asked to the terminal (OSC 11)", function()
        local dir = assert(fs.temp_dir())
        local helper = dir .. "/pty_helper"
        assert(process.run({LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c"}))
        local script = dir .. "/bg.lua"
        assert(fs.write(script, [[
local tty = require("@std.tty")
local result = tty.raw(function()
    io.write("\1"); io.stdout:flush()
    return tostring(tty.background())
end)
io.write("\n=", result, "\n")
]]))
        local function ask(answer)
            local r = assert(process.run({helper, "80", "24", answer, "0", LUNA, "run", script}, {timeout = 60}))
            return r.stdout:match("\n=([^\r\n]*)")
        end
        test.eq(ask("\27]11;rgb:ffff/ffff/ffff\27\\\27[5;1R"), "light")
        test.eq(ask("\27]11;rgb:1e1e/1e1e/2e2e\7\27[5;1R"), "dark")
        test.eq(ask("\27[5;1R"), "nil") -- no answer to OSC 11
        fs.remove(dir, {recursive = true})
    end)
end)
