local http = require("socket.http")
local https = require("ssl.https")
local ltn12 = require("ltn12")
local JSON = require("rapidjson")
local _ = require("gettext")

local Constants = require("ks_constants")
local Helpers = require("ks_helpers")
local OAuth = require("api/oauth/ks_oauth_api")
local OAuthLogin = require("api/oauth/ks_oauth_login")

local MEDIA_FIELDS =
"id,title,alternative_titles,main_picture,start_date,media_type,num_volumes,num_chapters,nsfw,my_list_status"

local function urlencode(value)
    return (tostring(value):gsub("[^%w%-_%.~]", function(char)
        return string.format("%%%02X", string.byte(char))
    end))
end

local function formatDate(date)
    if type(date) ~= "table" or not date.year or not date.month or not date.day then
        return nil
    end
    return string.format("%04d-%02d-%02d", date.year, date.month, date.day)
end

local function parseDate(date_string)
    if type(date_string) ~= "string" then
        return nil
    end
    local year, month, day = date_string:match("^(%d+)-(%d+)-(%d+)$")
    if not year then
        return nil
    end
    return {
        year = tonumber(year),
        month = tonumber(month),
        day = tonumber(day),
    }
end

local MAL_STATUS_TO_CANONICAL = {
    reading = "CURRENT",
    completed = "COMPLETED",
    on_hold = "PAUSED",
    dropped = "DROPPED",
    plan_to_read = "PLANNING",
}

local CANONICAL_STATUS_TO_MAL = {
    CURRENT = "reading",
    COMPLETED = "completed",
    PAUSED = "on_hold",
    DROPPED = "dropped",
    PLANNING = "plan_to_read",
    REPEATING = "reading",
}

local MEDIA_TYPE_TO_FORMAT = {
    manga = "MANGA",
    novel = "NOVEL",
    light_novel = "NOVEL",
    one_shot = "ONE_SHOT",
    doujinshi = "DOUJINSHI",
    manhwa = "MANGA",
    manhua = "MANGA",
    oel = "MANGA",
}

local function normalizeMediaListEntry(list_status, media_id)
    if type(list_status) ~= "table" then
        return nil
    end
    return {
        id = nil,
        mediaId = media_id,
        status = MAL_STATUS_TO_CANONICAL[list_status.status],
        score = list_status.score,
        chaptersProgress = list_status.num_chapters_read,
        volumesProgress = list_status.num_volumes_read,
        ["repeat"] = list_status.num_times_reread,
        notes = list_status.comments,
        startedAt = parseDate(list_status.start_date),
        completedAt = parseDate(list_status.finish_date),
        updatedAt = list_status.updated_at,
    }
end

local function normalizeMedia(mal)
    local alternative_titles = mal.alternative_titles or {}
    local main_picture = mal.main_picture or {}

    return {
        id = mal.id,
        title = {
            userPreferred = mal.title,
            english = alternative_titles.en,
            romaji = mal.title,
            native = alternative_titles.ja,
        },
        format = MEDIA_TYPE_TO_FORMAT[mal.media_type],
        chapters = mal.num_chapters ~= 0 and mal.num_chapters or nil,
        volumes = mal.num_volumes ~= 0 and mal.num_volumes or nil,
        startDate = parseDate(mal.start_date),
        coverImage = {
            medium = main_picture.medium,
        },
        isAdult = mal.nsfw == "black",
        inLibrary = mal.my_list_status ~= nil,
        mediaListEntry = normalizeMediaListEntry(mal.my_list_status, mal.id),
    }
end

---@class MyAnimeListAPI
local MyAnimeListAPI = {}
MyAnimeListAPI.__index = MyAnimeListAPI

function MyAnimeListAPI:new(credentials, filter_adult_content)
    local obj = setmetatable({}, self)
    obj:init(credentials, filter_adult_content)
    return obj
end

---@param credentials { access_token: string, refresh_token: string? }?
---@param filter_adult_content boolean
function MyAnimeListAPI:init(credentials, filter_adult_content)
    self.token = credentials and credentials.access_token or nil
    self.refresh_token = credentials and credentials.refresh_token or nil
    self.filter_adult_content = filter_adult_content ~= false
    self.oauth = OAuth:new()
end

---Starts a MyAnimeList OAuth login flow and shows a pairing dialog.
---@param on_success? fun(tokens: { access_token: string, refresh_token: string? })
---@param check_interval number?
function MyAnimeListAPI:login(on_success, check_interval)
    OAuthLogin.login {
        oauth = self.oauth,
        provider = "mal",
        title = _("MyAnimeList login"),
        on_success = on_success,
        check_interval = check_interval,
    }
end

---Refreshes the access token using the stored refresh token.
---@return boolean success
---@return string? error_message
---@return boolean? invalid_credentials True when the stored credentials are dead and should be cleared
function MyAnimeListAPI:refreshToken()
    if not self.refresh_token or self.refresh_token == "" then
        return false, "No refresh token is available", true
    end

    local payload = JSON.encode({ refresh_token = self.refresh_token })
    local response_chunks = {}

    local res, code = http.request({
        url = Constants.OAUTH_BRIDGE_SERVER_URL .. "/oauth/refresh/mal",
        method = "POST",
        headers = {
            ["Content-Type"] = "application/json",
            ["Content-Length"] = #payload,
        },
        source = ltn12.source.string(payload),
        sink = ltn12.sink.table(response_chunks),
    })

    if not res then
        return false, "Network error: " .. tostring(code)
    end

    local response_string = table.concat(response_chunks)
    local success, decoded = pcall(JSON.decode, response_string)

    if not success or type(decoded) ~= "table" then
        return false, "Error decoding JSON. HTTP Code: " .. tostring(code)
    end

    local status = tonumber(code)
    if status ~= 200 then
        local invalid_credentials = status == 400 or status == 401
        return false,
            decoded.error or ("Token refresh failed. HTTP Code: " .. tostring(code)),
            invalid_credentials
    end

    -- MAL rotates the refresh token on every refresh, so a response without a
    -- new refresh token means the old one is already dead.
    if not decoded.access_token or not decoded.refresh_token then
        return false, "Token refresh returned an invalid response", true
    end

    self.token = decoded.access_token
    self.refresh_token = decoded.refresh_token

    return true
end

---@param method string
---@param path string
---@param query? table
---@param form? table
---@return table|nil response
---@return string|nil error
function MyAnimeListAPI:request(method, path, query, form)
    local url = Constants.MAL_API_URL .. path
    if query and next(query) then
        local parts = {}
        for key, value in pairs(query) do
            parts[#parts + 1] = urlencode(key) .. "=" .. urlencode(value)
        end
        url = url .. "?" .. table.concat(parts, "&")
    end

    local body
    if form and next(form) then
        local parts = {}
        for key, value in pairs(form) do
            parts[#parts + 1] = urlencode(key) .. "=" .. urlencode(value)
        end
        body = table.concat(parts, "&")
    end

    local headers = {
        ["Accept"] = "application/json",
    }
    if body then
        headers["Content-Type"] = "application/x-www-form-urlencoded"
        headers["Content-Length"] = #body
    end
    if self.token ~= nil and self.token ~= "" then
        headers["Authorization"] = "Bearer " .. self.token
    end

    local response_chunks = {}
    local res, code = https.request({
        url = url,
        method = method,
        headers = headers,
        source = body and ltn12.source.string(body) or nil,
        sink = ltn12.sink.table(response_chunks),
    })

    if not res then
        return nil, "Network error: " .. tostring(code)
    end

    local response_string = table.concat(response_chunks)
    local success, decoded = pcall(JSON.decode, response_string)

    if not success or type(decoded) ~= "table" then
        return nil, "Error decoding JSON. HTTP Code: " .. tostring(code)
    end

    local status = tonumber(code)
    if status and (status < 200 or status >= 300) then
        return nil, decoded.error or decoded.message
            or ("MyAnimeList request failed. HTTP Code: " .. tostring(code))
    end

    return Helpers:normalizeJsonNull(decoded), nil
end

---@param media_id integer
---@return Media|nil media
---@return string|nil error
function MyAnimeListAPI:getMedia(media_id)
    local result, error = self:request("GET", "/manga/" .. tostring(media_id), {
        fields = MEDIA_FIELDS,
    })
    if error or not result then
        return nil, error or "MyAnimeList didn't return anything"
    end
    if not result.id then
        return nil, "MyAnimeList returned an invalid response"
    end

    local media = normalizeMedia(result)
    if self.filter_adult_content and media.isAdult then
        return nil, "MyAnimeList returned an invalid response"
    end

    return media
end

---@param search_query string
---@return Media[]|nil media_list
---@return string|nil error
function MyAnimeListAPI:searchMedia(search_query)
    local result, error = self:request("GET", "/manga", {
        q = search_query,
        limit = 15,
        fields = MEDIA_FIELDS,
    })
    if error or not result then
        return nil, error or "MyAnimeList didn't return anything"
    end
    if type(result.data) ~= "table" then
        return nil, "MyAnimeList returned an invalid response"
    end

    local media_list = {}
    for _, item in ipairs(result.data) do
        if item.node then
            local media = normalizeMedia(item.node)
            if not self.filter_adult_content or not media.isAdult then
                media_list[#media_list + 1] = media
            end
        end
    end

    return media_list
end

---@return User|nil user
---@return string|nil error
function MyAnimeListAPI:getUser()
    local result, error = self:request("GET", "/users/@me")
    if error or not result then
        return nil, error or "MyAnimeList didn't return anything"
    end
    if not result.id then
        return nil, "MyAnimeList returned an invalid response"
    end

    return {
        id = result.id,
        name = result.name,
        -- MAL does not expose the user's score format; default to 10-point.
        scoreFormat = "POINT_10",
    }
end

---Creates or updates a MyAnimeList manga-list entry.
---@param list_entry_id? integer Unused by MAL; kept for AniList parity
---@param media_id? integer MyAnimeList manga ID
---@param values MediaListUpdateValues Fields to update
---@return MediaListEntry|nil result Updated list entry
---@return string|nil error_message Request or response error
function MyAnimeListAPI:updateMediaList(list_entry_id, media_id, values)
    local target_id = media_id or list_entry_id
    if target_id == nil then
        return nil, "A media ID is required"
    end

    if type(values) ~= "table" then
        return nil, "Update values are required"
    end

    local form = {}

    if values.status ~= nil then
        form.status = CANONICAL_STATUS_TO_MAL[values.status]
    end
    if values.score ~= nil then
        form.score = values.score
    end
    if values.chaptersProgress ~= nil then
        form.num_chapters_read = values.chaptersProgress
    end
    if values.volumesProgress ~= nil then
        form.num_volumes_read = values.volumesProgress
    end
    if values.repeat_count ~= nil then
        form.num_times_reread = values.repeat_count
    end
    if values.notes ~= nil then
        form.comments = values.notes
    end
    if values.startedAt ~= nil then
        form.start_date = formatDate(values.startedAt)
    end
    if values.completedAt ~= nil then
        form.finish_date = formatDate(values.completedAt)
    end

    local result, error = self:request(
        "PATCH",
        "/manga/" .. tostring(target_id) .. "/my_list_status",
        nil,
        form
    )
    if error or not result then
        return nil, error or "MyAnimeList didn't return anything"
    end
    if not result.status then
        return nil, "MyAnimeList returned an invalid response"
    end

    return normalizeMediaListEntry(result, target_id), nil
end

return MyAnimeListAPI
