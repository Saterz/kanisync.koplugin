local https = require("ssl.https")
local ltn12 = require("ltn12")
local JSON = require("rapidjson")
local _ = require("gettext")

local Constants = require("ks_constants")
local Helpers = require("ks_helpers")
local OAuth = require("api/oauth/ks_oauth_api")
local OAuthLogin = require("api/oauth/ks_oauth_login")
local Queries = require("api/anilist/ks_anilist_queries")

---@class AniListAPI
local AniListAPI = {}
AniListAPI.__index = AniListAPI

function AniListAPI:new(token, filter_adult_content)
    local obj = setmetatable({}, self)
    obj:init(token, filter_adult_content)
    return obj
end

---@param token string
---@param filter_adult_content boolean
function AniListAPI:init(token, filter_adult_content)
    self.token = token
    self.filter_adult_content = filter_adult_content ~= false
    self.oauth = OAuth:new()
end

local function normalizeFuzzyDate(date)
    if type(date) ~= "table" then
        return nil
    end
    return {
        year = date.year,
        month = date.month,
        day = date.day,
    }
end

local function normalizeMediaListEntry(entry)
    if type(entry) ~= "table" then
        return nil
    end
    return {
        id = entry.id,
        mediaId = entry.mediaId,
        status = entry.status,
        score = entry.score,
        chaptersProgress = entry.progress,
        volumesProgress = entry.progressVolumes,
        ["repeat"] = entry["repeat"],
        notes = entry.notes,
        startedAt = normalizeFuzzyDate(entry.startedAt),
        completedAt = normalizeFuzzyDate(entry.completedAt),
        updatedAt = entry.updatedAt,
    }
end

local function normalizeMedia(media)
    return {
        id = media.id,
        title = media.title,
        format = media.format,
        chapters = media.chapters,
        volumes = media.volumes,
        startDate = normalizeFuzzyDate(media.startDate),
        coverImage = media.coverImage,
        isAdult = media.isAdult,
        inLibrary = media.mediaListEntry ~= nil,
        mediaListEntry = normalizeMediaListEntry(media.mediaListEntry),
    }
end

---Starts an AniList OAuth login flow and shows a pairing dialog.
---@param on_success? fun(tokens: { access_token: string, refresh_token: string? })
---@param check_interval number?
function AniListAPI:login(on_success, check_interval)
    OAuthLogin.login {
        oauth = self.oauth,
        provider = "anilist",
        title = _("AniList login"),
        on_success = on_success,
        check_interval = check_interval,
    }
end

---@param query string
---@param variables? table
---@return table response
---@return nil error
---@overload fun(query: string, variables?: table): nil, string
function AniListAPI:request(query, variables)
    local payload = {
        query = query,
        variables = variables or {}
    }

    local body = JSON.encode(payload)
    local response_chunks = {}

    local headers = {
        ["Content-Type"] = "application/json",
        ["Content-Length"] = #body
    }

    if self.token ~= nil and self.token ~= "" then
        headers["Authorization"] = "Bearer " .. self.token
    end

    local res, code = https.request({
        url = Constants.ANILIST_API_URL,
        method = "POST",
        headers = headers,
        source = ltn12.source.string(body),
        sink = ltn12.sink.table(response_chunks)
    })

    if not res then
        return nil, "Network error: " .. tostring(code)
    end

    local response_string = table.concat(response_chunks)
    local success, decoded = pcall(JSON.decode, response_string)

    if success and type(decoded) == "table" then
        local result = Helpers:normalizeJsonNull(decoded)
        if not result then
            return nil, "AniList didn't send a response"
        end
        if result.errors then
            return nil, result.errors[1] and result.errors[1].message or "AniList request failed"
        end
        return result, nil
    else
        return nil, "Error decoding JSON. HTTP Code: " .. tostring(code)
    end
end

---@param media_id integer
---@return Media|nil media
---@return string|nil error
function AniListAPI:getMedia(media_id)
    local variables = {
        id = media_id
    }

    if self.filter_adult_content then
        variables.isAdult = false
    end

    local result, error = self:request(Queries.GET_MEDIA, variables)

    if error then
        return nil, error
    end
    if not result.data or not result.data.Media then
        return nil, "AniList returned an invalid response"
    end

    return normalizeMedia(result.data.Media)
end

---@param search_query string
---@return Media[]|nil media_list
---@return string|nil error
function AniListAPI:searchMedia(search_query)
    local variables = {
        search = search_query
    }

    if self.filter_adult_content then
        variables.isAdult = false
    end

    local result, error = self:request(Queries.SEARCH_MEDIA, variables)

    if error then
        return nil, error
    end
    if not result.data or not result.data.Page then
        return nil, "AniList returned an invalid response"
    end

    local media_list = {}
    for _, media in ipairs(result.data.Page.media) do
        media_list[#media_list + 1] = normalizeMedia(media)
    end

    return media_list
end

---@return User|nil user
---@return string|nil error
function AniListAPI:getUser()
    local result, error = self:request(Queries.GET_USER)
    if error then
        return nil, error
    end
    if not result.data or not result.data.Viewer then
        return nil, "AniList returned an invalid response"
    end

    local user = result.data.Viewer
    return {
        id = user.id,
        name = user.name,
        scoreFormat = user.mediaListOptions.scoreFormat
    }
end

---Creates or updates an AniList media-list entry.
---@param list_entry_id? integer Existing MediaList entry ID
---@param media_id? integer AniList media ID, used when no entry ID is available
---@param values MediaListUpdateValues Fields to update
---@return MediaListEntry|nil result Updated MediaList entry
---@return string|nil error_message Request or response error
function AniListAPI:updateMediaList(list_entry_id, media_id, values)
    if list_entry_id == nil and media_id == nil then
        return nil, "A list entry ID or media ID is required"
    end

    if type(values) ~= "table" then
        return nil, "Update values are required"
    end

    local variables = {
        listEntryId = list_entry_id,

        -- Use mediaId only when an entry ID is unavailable.
        mediaId = list_entry_id == nil and media_id or nil,

        status = values.status,
        score = values.score,
        progress = values.chaptersProgress,
        progressVolumes = values.volumesProgress,
        ["repeat"] = values.repeat_count,
        notes = values.notes,
        startedAt = values.startedAt,
        completedAt = values.completedAt,
    }

    local result, error = self:request(Queries.UPDATE_MEDIA_LIST, variables)

    if error then
        return nil, error
    end
    if not result.data or not result.data.SaveMediaListEntry then
        return nil, "AniList returned an invalid response"
    end

    return normalizeMediaListEntry(result.data.SaveMediaListEntry), nil
end

return AniListAPI
