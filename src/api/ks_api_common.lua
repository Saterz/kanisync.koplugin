local JSON = require("rapidjson")

local Common = {}

---@param value table
---@return table|nil
function Common:normalizeJsonNull(value)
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

return Common
