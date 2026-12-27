local Helpers = {}

function Helpers.trim(value)
    return value:match("^%s*(.-)%s*$")
end

return Helpers
