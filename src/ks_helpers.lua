local JSON = require("rapidjson")

local Helpers = {}

function Helpers.trim(value)
    return value:match("^%s*(.-)%s*$")
end

---@param value table
---@return table|nil
function Helpers:normalizeJsonNull(value)
    if value == JSON.null then
        return nil
    end
    if type(value) == "table" then
        for key, child in pairs(value) do
            value[key] = self:normalizeJsonNull(child)
        end
    end
    return value
end

return Helpers
