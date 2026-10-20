local out, parts = "", {}
for i = 1, 3 do out = out .. i end --! L5050
while #out < 10 do out = out .. "x" end --! L5050
for _, v in ipairs({1}) do parts.text = parts.text .. v end --! L5050
out = out .. "!"
for i = 1, 3 do
    local line = ""
    local f = function() line = line .. i end
    f()
end
for _, w in ipairs({"a"}) do
    local s = w
    s = s .. "!"
    print(s)
end
