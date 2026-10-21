-- luna fmt's sort_requires (luna.cmd.fmt.requires): a file's leading block
-- of `local x = require("m")` lines sorted by module, nothing else moved.
local sort = require("luna.cmd.fmt.requires")
local test = require("@std.test")

test("the leading block, after the opening comments, sorted by module; comments go with their line", function()
    test.eq(sort('-- a module\n\nlocal t = require("@std.test")\nlocal fs = require("@std.fs") -- files\n'
        .. 'local a = require("app.a")\n\nlocal x = 1\n'),
        '-- a module\n\nlocal fs = require("@std.fs") -- files\nlocal t = require("@std.test")\n'
        .. 'local a = require("app.a")\n\nlocal x = 1\n')
end)

test("only the first block; a bare require or any other line ends it", function()
    local text = 'local b = require("b")\nrequire("side.effect")\nlocal a = require("a")\n'
    test.eq(sort(text), text)
    test.eq(sort('local b = require("b")\nlocal a = require("a")\n\nlocal d = require("d")\nlocal c = require("c")\n'),
        'local a = require("a")\nlocal b = require("b")\n\nlocal d = require("d")\nlocal c = require("c")\n')
end)

test("nothing to sort: the same text, with or without its final newline", function()
    for _, text in ipairs({"", "print(1)", 'local a = require("a")\n', 'local a = require("a")\nlocal b = require("b")'}) do
        test.eq(sort(text), text)
    end
    test.eq(sort('local b = require("b")\nlocal a = require("a")'), 'local a = require("a")\nlocal b = require("b")')
end)

test("only exact requires: a line with more code after the call, or none at all, ends the block", function()
  for _, text in ipairs({
    'local b = require("b"); f()\nlocal a = require("a")\n',
    'local b = require("b") .. x\nlocal a = require("a")\n',
    'local b = require("b").x\nlocal a = require("a")\n',
    'local b = require("b\\"")\nlocal a = require("a")\n',
    'local b = require("b") --[[ a\nlong comment ]]\nlocal a = require("a")\n',
  }) do
    test.eq(sort(text), text)
  end
end)

test("a name declared twice, or a long comment before the block, leaves the file as it is", function()
  local twice = 'local b = require("b")\nlocal b = require("a")\nprint(b)\n'
  test.eq(sort(twice), twice)
  local long = '--[[\nlocal z = require("z")\n]]\nlocal b = require("b")\nlocal a = require("a")\n'
  test.eq(sort(long), long)
  local level = '--[==[ x ]==]\nlocal b = require("b")\nlocal a = require("a")\n'
  test.eq(sort(level), level)
end)

test("a shebang is skipped like a comment", function()
  test.eq(sort('#!/usr/bin/env luna\nlocal b = require("b")\nlocal a = require("a")\n'),
    '#!/usr/bin/env luna\nlocal a = require("a")\nlocal b = require("b")\n')
end)
