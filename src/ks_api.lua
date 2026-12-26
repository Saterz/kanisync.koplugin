local https = require("ssl.https")
local ltn12 = require("ltn12")
local JSON = require("rapidjson")
-- local logger = require("logger")

local AniListApi = require("api/anilist/ks_anilist_api")

---@class KanisyncApi
---@field token string User provided AniList token
local KanisyncApi = {}
KanisyncApi.__index = KanisyncApi

function KanisyncApi:new(token, filter_adult_content)
    local obj = setmetatable({}, self)
    obj:init(token, filter_adult_content)
    return obj
end

---@param token string
---@param filter_adult_content boolean
function KanisyncApi:init(token, filter_adult_content)
    self.token = token
    self.filter_adult_content = filter_adult_content ~= false
    self.anilist = AniListApi:new(token, filter_adult_content)
end

---@param image_url string
---@return string|nil image_data
---@return string|nil error
function KanisyncApi.downloadImage(image_url)
    local chunks = {}
    local success, res, code = pcall(https.request, {
        url = image_url,
        sink = ltn12.sink.table(chunks),
    })

    if not success or not res or tonumber(code) ~= 200 then
        return nil, "Unable to download image"
    end

    return table.concat(chunks)
end

return KanisyncApi
