local https = require("ssl.https")
local ltn12 = require("ltn12")
-- local logger = require("logger")

local AniListAPI = require("api/anilist/ks_anilist_api")
local MyAnimeListAPI = require("api/myanimelist/ks_myanimelist_api")

---@class KanisyncAPI
local KanisyncAPI = {}
KanisyncAPI.__index = KanisyncAPI

function KanisyncAPI:new(anilist_token, mal_credentials, filter_adult_content)
    local obj = setmetatable({}, self)
    obj:init(anilist_token, mal_credentials, filter_adult_content)
    return obj
end

---@param anilist_token string?
---@param mal_credentials { access_token: string, refresh_token: string? }?
---@param filter_adult_content boolean
function KanisyncAPI:init(anilist_token, mal_credentials, filter_adult_content)
    self.anilist = AniListAPI:new(anilist_token, filter_adult_content)
    self.mal = MyAnimeListAPI:new(mal_credentials, filter_adult_content)
end

---@param image_url string
---@return string|nil image_data
---@return string|nil error
function KanisyncAPI.downloadImage(image_url)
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

return KanisyncAPI
