-- @std.class: classes (internals/specs/std-class.md).
--
-- A class is a proxy (an empty table): every assignment to it goes
-- through __newindex, so a metamethod or property defined at any time
-- reaches the subclasses. Behind it:
--   methods[cls]  its fields, chained to the parent's (instances look
--                 methods up there: a table, no function call);
--   meta[cls]     the instances' metatable: __index = methods[cls], and
--                 the metamethods, copied from the parent because Lua
--                 looks them up with rawget.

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
--- Calling the class (or `Class:new(...)`) makes an instance and runs its
--- `init(...)`. For LuaLS, a root class declares
--- `---@class Animal: std.class.Class` and an `---@overload` gives
--- instances their type.
---
--- ```lua
--- ---@class Dog: Animal
--- ---@overload fun(name: string): Dog
--- local Dog = class("Dog", Animal)
--- function Dog:init(name) Dog.super.init(self, name) end
--- ```
---@param name string
---@param parent? std.class.Class
---@return std.class.Class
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

--- Makes an instance (the same as calling the class).
---@return any
function Class:new(...)
  return construct(self, ...)
end

--- Copies the fields of each mixin that the class does not define itself
--- (metamethods included); returns the class.
---
--- ```lua
--- # local Animal = class("Animal")
--- # function Animal:init(name) self.name = name end
--- # local Dog = class("Dog", Animal)
--- # local rex = Dog("Rex")
--- # local Serializable = {serialize = function(self) return self.name end}
--- # local Rect = class("Rect")
--- Dog:include(Serializable)
--- ```
---@param ... table
---@return std.class.Class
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

--- A computed field: reading `obj[name]` calls `get(obj)`; writing calls
--- `set(obj, value)`, or raises when there is no setter. Returns the
--- class.
---
--- ```lua
--- # local Animal = class("Animal")
--- # function Animal:init(name) self.name = name end
--- # local Dog = class("Dog", Animal)
--- # local rex = Dog("Rex")
--- # local Serializable = {serialize = function(self) return self.name end}
--- # local Rect = class("Rect")
--- Rect:property("area", function(self) return self.w * self.h end)
--- ```
---@param name string
---@param get fun(obj: any): any
---@param set? fun(obj: any, value: any)
---@return std.class.Class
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

--- Whether `x` is a class made by `@std.class`.
---@param x any
---@return boolean
function M.is_class(x)
  return info[x] ~= nil
end

--- The class of an instance, or `nil`.
---@param obj any
---@return std.class.Class?
function M.of(obj)
  local mt = getmetatable(obj)
  return mt and class_of[mt] or nil
end

--- Whether `obj` is an instance of `cls` or of a subclass.
---
--- ```lua
--- # local Animal = class("Animal")
--- # function Animal:init(name) self.name = name end
--- # local Dog = class("Dog", Animal)
--- # local rex = Dog("Rex")
--- # local Serializable = {serialize = function(self) return self.name end}
--- # local Rect = class("Rect")
--- class.is_instance(rex, Animal)   --> true
--- ```
---@param obj any
---@param cls std.class.Class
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
