--- A name as a slug.
---@param s string
---@return string
return function(s) return (s:lower():gsub("%s+", "-")) end
