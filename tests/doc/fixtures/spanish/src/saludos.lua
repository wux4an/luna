-- Saludos en español.
local saludos = {}

--- Saluda a alguien por su nombre.
---@param nombre string a quién saludar
---@return string saludo
function saludos.hola(nombre)
  return "¡Hola, " .. nombre .. "!"
end

saludos.idioma = "es"

return saludos
