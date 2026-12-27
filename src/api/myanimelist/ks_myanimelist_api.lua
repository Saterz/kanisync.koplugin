---@class MyAnimeListApi
local MyAnimeListAPI = {}
MyAnimeListAPI.__index = MyAnimeListAPI

function MyAnimeListAPI:new(token, filter_adult_content)
    local obj = setmetatable({}, self)
    obj:init(token, filter_adult_content)
    return obj
end

---@param token string
---@param filter_adult_content boolean
function MyAnimeListAPI:init(token, filter_adult_content)
    self.token = token
    self.filter_adult_content = filter_adult_content ~= false
end

return MyAnimeListAPI
