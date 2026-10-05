-- @std.class (docs/specs/std-class.md).
local class = require("@std.class")
local test = require("@std.test")

---@class Animal: std.class.Class
---@field name string
local Animal = class("Animal")

function Animal:init(name) self.name = name end
function Animal:speak() return "..." end
function Animal:__tostring() return "animal " .. self.name end

---@class Dog: Animal
---@field breed string
---@overload fun(name: string, breed?: string): Dog
local Dog = class("Dog", Animal)

function Dog:init(name, breed)
    Dog.super.init(self, name)
    self.breed = breed
end
function Dog:speak() return "woof" end

---@class Puppy: Dog
local Puppy = class("Puppy", Dog)
function Puppy:speak() return Dog.speak(self) .. "!" end

test("instances, init chains, super", function()
    local rex = Dog("Rex", "lab")
    test.eq({rex.name, rex.breed, rex:speak()}, {"Rex", "lab", "woof"})
    local bit = Puppy:new("Bit", "pug")
    test.eq({bit.name, bit:speak()}, {"Bit", "woof!"})
    test.eq(Animal("x"):speak(), "...")
    test.eq({Dog.name, Dog.super, Animal.super}, {"Dog", Animal, nil})
    test.eq(tostring(Dog), "class Dog")
end)

test("metamethods are inherited, also when defined later", function()
    local rex = Dog("Rex", "lab")
    test.eq(tostring(rex), "animal Rex", "from the parent at creation")
    function Animal:__eq(other) return self.name == other.name end
    test.ok(Dog("a", "x") == Dog("a", "y"), "defined on the parent after the subclass")
    test.ok(Puppy("a") == Puppy("a"), "two levels down")
    function Dog:__tostring() return "dog " .. self.name end
    test.eq({tostring(rex), tostring(Puppy("p")), tostring(Animal("q"))}, {"dog Rex", "dog p", "animal q"})
    function Animal:__tostring() return "changed" end
    test.eq(tostring(rex), "dog Rex", "a subclass's own metamethod is kept")
end)

test("operators", function()
    local Vec = class("Vec")
    function Vec:init(x, y) self.x, self.y = x, y end
    function Vec.__add(a, b) return Vec(a.x + b.x, a.y + b.y) end
    function Vec.__lt(a, b) return a.x < b.x end
    function Vec:__call(k) return self[k] end
    function Vec.__concat(a, b) return tostring(a.x) .. tostring(b.x) end
    local v = Vec(1, 2) + Vec(3, 4)
    test.eq({v.x, v.y, Vec(1, 0) < Vec(2, 0), v("y"), Vec(1, 0) .. Vec(2, 0)}, {4, 6, true, 6, "12"})
end)

test("mixins do not override the class", function()
    local Named = {describe = function(self) return "I am " .. self.name end, speak = function() return "mixin" end}
    local Cat = class("Cat", Animal):include(Named)
    function Cat:speak() return "meow" end
    local tom = Cat("Tom")
    test.eq({tom:describe(), tom:speak()}, {"I am Tom", "meow"})
    local Fish = class("Fish", Animal)
    function Fish:speak() return "blub" end
    Fish:include(Named)
    test.eq(Fish("f"):speak(), "blub", "the class's own method wins")
    test.raises(function() Fish:include(1) end, "table expected")
end)

test("properties: computed, writable, read-only, inherited", function()
    local Rect = class("Rect")
    function Rect:init(w, h) self.w, self.h = w, h end
    Rect:property("area", function(self) return self.w * self.h end)
    Rect:property("width", function(self) return self.w end, function(self, v) self.w = v end)
    local r = Rect(2, 3)
    test.eq(r.area, 6)
    r.width = 10
    test.eq({r.w, r.area}, {10, 30})
    test.raises(function() r.area = 1 end, "Rect.area is read-only")
    local Square = class("Square", Rect)
    function Square:init(s) Rect.init(self, s, s) end
    test.eq(Square(4).area, 16)
    local Late = class("Late", Animal)
    Animal:property("upper", function(self) return self.name:upper() end)
    test.eq({Late("x").upper, Dog("rex").upper}, {"X", "REX"}, "a property added to the parent later")
    r.other = 5
    test.eq(rawget(r, "other"), 5, "plain fields still work")
end)

test("introspection", function()
    local rex = Puppy("Rex")
    test.ok(class.is_instance(rex, Puppy) and class.is_instance(rex, Dog) and class.is_instance(rex, Animal))
    test.ok(not class.is_instance(Animal("a"), Dog))
    test.ok(not class.is_instance({}, Animal) and not class.is_instance(1, Animal))
    test.ok(class.of(rex) == Puppy and class.of({}) == nil)
    test.ok(class.is_class(Dog) and not class.is_class({}))
    local fields = {}
    for k in pairs(Dog("a", "b")) do fields[#fields + 1] = k end
    table.sort(fields)
    test.eq(fields, {"breed", "name"}, "instances are plain tables")
end)

test("arguments and the alias", function()
    test.raises(function() class(1) end, "string expected")
    test.raises(function() class("X", {}) end, "a class expected")
    test.ok(require("std.class") == class)
end)
