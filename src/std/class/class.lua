-- Makes classes with single inheritance, mixins and computed properties.
--
-- Make a class with `class(name, parent?)` and define its methods with
-- `function Dog:speak() ... end`. Calling a class makes an instance and runs
-- its `init`. A subclass's `init` replaces its parent's: it runs the
-- parent's only when it calls `Dog.super.init(self, ...)`. Instances are
-- plain tables, so `pairs` lists their fields.
--
-- For LuaLS, declare a root class as `---@class Animal: std.class.Class`,
-- a subclass as `---@class Dog: Animal`, and type its instances with an
-- `---@overload fun(name: string): Dog` above the class.
--
-- # Examples
--
-- ```lua
-- local Animal = class("Animal")
-- function Animal:init(name) self.name = name end
-- function Animal:speak() return "..." end
--
-- local Dog = class("Dog", Animal)
-- function Dog:init(name, breed)
--   Dog.super.init(self, name)
--   self.breed = breed
-- end
-- function Dog:speak() return "woof" end
--
-- local rex = Dog("Rex", "lab")
-- rex:speak() --> "woof"
-- class.is_instance(rex, Animal) --> true
-- ```

-- (Developer notes: a class is a proxy (an empty table): every assignment to
-- it goes through __newindex, so a metamethod or property defined at any time
-- reaches the subclasses. Behind it:
--   methods[cls]  its fields, chained to the parent's (instances look
--                 methods up there: a table, no function call);
--   meta[cls]     the instances' metatable: __index = methods[cls], and
--                 the metamethods, copied from the parent because Lua
--                 looks them up with rawget.
-- internals/specs/std-class.md.)

local METAMETHODS = {
  __tostring = true,
  __eq = true,
  __lt = true,
  __le = true,
  __add = true,
  __sub = true,
  __mul = true,
  __div = true,
  __mod = true,
  __pow = true,
  __unm = true,
  __concat = true,
  __call = true,
  __len = true,
}

local weak = { __mode = "k" }
local info = setmetatable({}, weak) -- cls -> {name, super, subclasses, properties}
local methods = setmetatable({}, weak) -- cls -> fields
local meta = setmetatable({}, weak) -- cls -> instances' metatable
local class_of = setmetatable({}, weak) -- instances' metatable -> cls

--- A class made by [`@std.class`]: calling it makes an instance.
---
--- Its `name` and `super` are read-only: assigning either one raises.
---
--- # Examples
---
--- ```lua
--- local Dog = class("Dog")
--- Dog.name --> "Dog"
--- Dog.super --> nil
--- ```
---@class std.class.Class
---@field name string the class's name
---@field super any the parent class (`nil` for a root class)
---@overload fun(...): any
local Class = {}

-- Sets a metamethod on a class's instances and on the subclasses that
-- inherited the previous one (`old`); a subclass with its own keeps it.
local function set_metamethod(cls, key, value, old)
  rawset(meta[cls], key, value)
  for sub in pairs(info[cls].subclasses) do
    if rawget(meta[sub], key) == old then set_metamethod(sub, key, value, old) end
  end
end

-- The property `key` of a class or its ancestors.
local function property_of(cls, key)
  while cls do
    local p = info[cls].properties
    if p and p[key] then return p[key] end
    cls = info[cls].super
  end
  return nil
end

-- Instances of a class with properties look fields up through functions.
local function use_properties(cls)
  local m, fields = meta[cls], methods[cls]
  m.__index = function(obj, key)
    local p = property_of(cls, key)
    if p then return p.get(obj) end
    return fields[key]
  end
  m.__newindex = function(obj, key, value)
    local p = property_of(cls, key)
    if not p then
      rawset(obj, key, value)
    elseif p.set then
      p.set(obj, value)
    else
      error(("%s.%s is read-only"):format(info[cls].name, tostring(key)), 2)
    end
  end
  for sub in pairs(info[cls].subclasses) do use_properties(sub) end
end

local function construct(cls, ...)
  local obj = setmetatable({}, meta[cls])
  local init = methods[cls].init
  if init then init(obj, ...) end
  return obj
end

local proxy_meta = {
  __index = function(cls, key)
    local i = info[cls]
    if key == "name" then return i.name end
    if key == "super" then return i.super end
    local v = methods[cls][key]
    if v ~= nil then return v end
    return Class[key]
  end,
  __newindex = function(cls, key, value)
    if key == "name" or key == "super" then
      error(("cannot change %s of a class"):format(key), 2)
    end
    rawset(methods[cls], key, value)
    if METAMETHODS[key] then set_metamethod(cls, key, value, rawget(meta[cls], key)) end
  end,
  __call = construct,
  __tostring = function(cls) return "class " .. info[cls].name end,
}

--- Makes a class named `name`, optionally inheriting from `parent`.
---
--- Calling the class makes an instance and runs its `init` with the
--- arguments. Metamethods of the class apply to its instances and its
--- subclasses, also when they are defined later.
---
--- # Examples
---
--- ```lua
--- local Animal = class("Animal")
--- function Animal:init(name) self.name = name end
--- function Animal:speak() return "..." end
---
--- local Dog = class("Dog", Animal)
--- function Dog:speak() return "woof" end
---
--- Dog("Rex").name --> "Rex"
--- Dog("Rex"):speak() --> "woof"
--- ```
---
--- With an `init` of its own that runs the parent's:
---
--- ```lua
--- # local Animal = class("Animal")
--- # function Animal:init(name) self.name = name end
--- local Dog = class("Dog", Animal)
--- function Dog:init(name, breed)
---   Dog.super.init(self, name)
---   self.breed = breed
--- end
--- Dog("Rex", "lab").breed --> "lab"
--- ```
---
--- # Raises
---
--- Raises if `name` is not a string or `parent` is not a class.
---
--- ```lua should-raise
--- class(1)
--- ```
---
--- # Notes
---
--- - Lua 5.1 runs no `__gc` for tables: a class does not promise finalizers.
---@param name string the class's name, as `tostring` of the class shows it
---@param parent? std.class.Class the parent class; `nil` makes a root class
---@return std.class.Class cls the class made here
local function class(name, parent)
  if type(name) ~= "string" then
    error(("bad argument #1 to 'class' (string expected, got %s)"):format(type(name)), 2)
  end
  if parent ~= nil and not info[parent] then
    error("bad argument #2 to 'class' (a class expected)", 2)
  end
  local cls = setmetatable({}, proxy_meta)
  info[cls] = { name = name, super = parent, subclasses = setmetatable({}, weak) }
  local fields = setmetatable({}, parent and { __index = methods[parent] } or nil)
  methods[cls] = fields
  local m = { __index = fields }
  meta[cls] = m
  class_of[m] = cls
  if parent then
    info[parent].subclasses[cls] = true
    for key in pairs(METAMETHODS) do
      local value = rawget(meta[parent], key)
      if value ~= nil then m[key] = value end
    end
    if rawget(meta[parent], "__newindex") then use_properties(cls) end
  end
  return cls
end

--- Makes an instance, as calling the class does.
---
--- # Examples
---
--- ```lua
--- # local Animal = class("Animal")
--- # function Animal:init(name) self.name = name end
--- # local Dog = class("Dog", Animal)
--- Dog:new("Rex").name --> "Rex"
--- ```
---@param ... any the arguments that `init` receives
---@return any instance the instance, with the class's metatable
function Class:new(...)
  return construct(self, ...)
end

--- Copies the fields of each mixin that the class does not define itself.
---
--- Metamethods are copied too. A field the class only inherits is replaced
--- by the mixin's; of two mixins with the same field, the first one wins.
---
--- # Examples
---
--- ```lua
--- # local Animal = class("Animal")
--- # function Animal:init(name) self.name = name end
--- # local Dog = class("Dog", Animal)
--- local Serializable = {serialize = function(self) return self.name end}
--- Dog:include(Serializable)
--- Dog("Rex"):serialize() --> "Rex"
--- ```
---
--- # Raises
---
--- Raises if a mixin is not a table.
---
--- ```lua should-raise
--- class("Cat"):include(1)
--- ```
---@param ... table the mixins, in the order they are copied
---@return std.class.Class class the same class, so calls can chain
function Class:include(...)
  for i = 1, select("#", ...) do
    local mixin = select(i, ...)
    if type(mixin) ~= "table" then
      error(("bad argument #%d to 'include' (table expected, got %s)"):format(i, type(mixin)), 2)
    end
    for key, value in pairs(mixin) do
      if rawget(methods[self], key) == nil then self[key] = value end
    end
  end
  return self
end

--- Adds a computed field: reading it calls `get`, writing it calls `set`.
---
--- A property without `set` is read-only. It reaches the instances and the
--- subclasses at any time, also when instances already exist.
---
--- # Examples
---
--- ```lua
--- # local Rect = class("Rect")
--- # function Rect:init(w, h) self.w, self.h = w, h end
--- Rect:property("area", function(self) return self.w * self.h end)
--- Rect(2, 3).area --> 6
--- ```
---
--- With a setter:
---
--- ```lua
--- # local Rect = class("Rect")
--- # function Rect:init(w, h) self.w, self.h = w, h end
--- # Rect:property("area", function(self) return self.w * self.h end)
--- Rect:property("width", function(self) return self.w end, function(self, value) self.w = value end)
--- local r = Rect(2, 3)
--- r.width = 10
--- r.area --> 30
--- ```
---
--- # Raises
---
--- Raises if `name` is not a string, or `get` or `set` is not a function.
--- Writing a property without a setter raises too.
---
--- ```lua should-raise
--- # local Rect = class("Rect")
--- # Rect:property("area", function(self) return 6 end)
--- Rect().area = 1
--- ```
---@param name string the property's name
---@param get fun(obj: any): any returns the value of the property for `obj`
---@param set? fun(obj: any, value: any) stores `value` for `obj`; without it the property is read-only
---@return std.class.Class class the same class, so calls can chain
function Class:property(name, get, set)
  if type(name) ~= "string" then error("bad argument #1 to 'property' (string expected)", 2) end
  if type(get) ~= "function" then error("bad argument #2 to 'property' (function expected)", 2) end
  if set ~= nil and type(set) ~= "function" then error("bad argument #3 to 'property' (function expected)", 2) end
  local i = info[self]
  i.properties = i.properties or {}
  i.properties[name] = { get = get, set = set }
  if not rawget(meta[self], "__newindex") then use_properties(self) end
  return self
end

local M = setmetatable({}, { __call = function(_, ...) return class(...) end })

--- Returns `true` if `x` is a class made by this module.
---
--- # Examples
---
--- ```lua
--- class.is_class(class("Dog")) --> true
--- class.is_class({}) --> false
--- ```
---@param x any the value to test
---@return boolean
function M.is_class(x)
  return info[x] ~= nil
end

--- Returns the class of an instance, or `nil` for any other value.
---
--- # Examples
---
--- ```lua
--- # local Dog = class("Dog")
--- class.of(Dog()) == Dog --> true
--- class.of({}) --> nil
--- ```
---@param obj any the value to ask about
---@return std.class.Class?
function M.of(obj)
  local mt = getmetatable(obj)
  return mt and class_of[mt] or nil
end

--- Returns `true` if `obj` is an instance of `cls` or of one of its subclasses.
---
--- # Examples
---
--- ```lua
--- # local Animal = class("Animal")
--- # local Dog = class("Dog", Animal)
--- class.is_instance(Dog(), Animal) --> true
--- class.is_instance(Animal(), Dog) --> false
--- ```
---@param obj any the value to test
---@param cls std.class.Class the class, or a parent of the instance's class
---@return boolean
function M.is_instance(obj, cls)
  local c = M.of(obj)
  while c do
    if c == cls then return true end
    c = info[c].super
  end
  return false
end

---@overload fun(name: string, parent?: std.class.Class): std.class.Class
return M
