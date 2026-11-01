-- A user of the app.

---@class Person
---@field name string the person's name
local Person = {}

---@class User: Person
---@field age integer
local User = setmetatable({}, { __index = Person })
User.__index = User

--- Makes a user.
---@param name string
---@param age integer
---@return User
function User.new(name, age) return setmetatable({ name = name, age = age }, User) end

--- How the user is greeted.
---@return string
function User:greeting() return "Hello, " .. self.name end

---@deprecated use User:greeting
function User:hi() return self:greeting() end

return User
