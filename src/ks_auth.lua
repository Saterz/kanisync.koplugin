local logger = require("logger")
local UIManager = require("ui/uimanager")
local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local JSON = require("rapidjson")
local T = ffiUtil.template
local _ = require("gettext")

local Constants = require("ks_constants")
local Helpers = require("ks_helpers")

---@class Auth
---@field plugin Kanisync
local Auth = {}
Auth.__index = Auth

---@param plugin Kanisync
---@return Auth
function Auth:new(plugin)
    local obj = setmetatable({}, self)
    obj:init(plugin)
    return obj
end

function Auth:init(plugin)
    self.plugin = plugin
end

---@param provider "anilist" | "mal"
---@return string?
function Auth:getToken(provider)
    if provider == "anilist" then
        local token_file = io.open(Constants.ANILIST_TOKEN_PATH, "r")
        if not token_file then
            logger.dbg("Kanisync | anilist_token.key is missing")
            return
        end

        local token = token_file:read("*a")
        token_file:close()

        token = token and Helpers.trim(token)
        if token and token ~= "" then
            return token
        end

        logger.warn("Kanisync | No token found in anilist_token.key")
    elseif provider == "mal" then
        local credentials = self:getMALCredentials()
        return credentials and credentials.access_token or nil
    else
        logger.warn("Kanisync | Unknown provider: " .. tostring(provider))
        return
    end
end

---@return { access_token: string, refresh_token: string? }?
function Auth:getMALCredentials()
    local credentials_file = io.open(Constants.MAL_CREDENTIALS_PATH, "r")
    if not credentials_file then
        logger.dbg("Kanisync | mal_credentials.json is missing")
        return
    end

    local content = credentials_file:read("*a")
    credentials_file:close()

    if not content or content == "" then
        logger.warn("Kanisync | No credentials found in mal_credentials.json")
        return
    end

    local success, decoded = pcall(JSON.decode, content)
    if not success or type(decoded) ~= "table" then
        logger.warn("Kanisync | Could not parse mal_credentials.json")
        return
    end

    local access_token = type(decoded.access_token) == "string"
        and Helpers.trim(decoded.access_token) or nil
    if not access_token or access_token == "" then
        logger.warn("Kanisync | No access token found in mal_credentials.json")
        return
    end

    local refresh_token = type(decoded.refresh_token) == "string"
        and Helpers.trim(decoded.refresh_token) or nil
    if refresh_token == "" then
        refresh_token = nil
    end

    return {
        access_token = access_token,
        refresh_token = refresh_token,
    }
end

---@param provider "anilist" | "mal"
---@return boolean
function Auth:hasToken(provider)
    local token
    if provider == "anilist" then
        token = self.plugin.anilist_token
    elseif provider == "mal" then
        token = self.plugin.mal_token
    else
        logger.warn("Kanisync | Unknown provider: " .. tostring(provider))
        return false
    end
    return token ~= nil and token ~= ""
end

---@param provider "anilist" | "mal"
---@param token string
---@param refresh_token? string
function Auth:setToken(provider, token, refresh_token)
    token = Helpers.trim(token or "")

    if provider == "anilist" then
        local token_file = assert(io.open(Constants.ANILIST_TOKEN_PATH, "wb"))
        token_file:write(token)
        token_file:close()
    elseif provider == "mal" then
        refresh_token = refresh_token and Helpers.trim(refresh_token) or nil
        local credentials = {
            access_token = token,
            refresh_token = refresh_token,
        }
        local credentials_file = assert(io.open(Constants.MAL_CREDENTIALS_PATH, "wb"))
        credentials_file:write(JSON.encode(credentials))
        credentials_file:close()
    else
        logger.warn("Kanisync | Unknown provider: " .. tostring(provider))
        return
    end

    self.plugin[provider .. "_token"] = token
    self.plugin.api[provider].token = token
    if provider == "mal" then
        self.plugin.api.mal.refresh_token = refresh_token
    end
    self.plugin[provider .. "_user"] = nil
    self.plugin.settings:delSetting(provider .. "_user"):flush()

    if not self:hasToken(provider) then
        local message = provider == "anilist"
            and _("AniList token removed")
            or _("MyAnimeList token removed")
        self.plugin.kanisync_ui.ephemeralMessage(message)
        return
    end

    local loading = self.plugin.kanisync_ui.showMessage(_("Verifying token..."))
    UIManager:tickAfterNext(function()
        self:refreshUser(provider, function()
            UIManager:close(loading)
        end)
    end)
end

---@param provider "anilist" | "mal"
---@param completion_callback fun()
function Auth:refreshUser(provider, completion_callback)
    local provider_name = Constants.PROVIDER_NAMES[provider]
    if not provider_name then
        logger.warn("Kanisync | Unknown provider: " .. tostring(provider))
        completion_callback()
        return
    end

    local user_field = provider .. "_user"

    if not self:hasToken(provider) then
        self.plugin[user_field] = nil
        self.plugin.settings:delSetting(user_field):flush()
        completion_callback()
        self.plugin.kanisync_ui.ephemeralMessage(
            T(_("No %1 access token is configured."), provider_name)
        )
        return
    end

    NetworkMgr:runWhenOnline(function()
        local user, error = self.plugin.api[provider]:getUser()
        if error then
            self.plugin[user_field] = nil
            logger.err("Kanisync | Could not retrieve " .. provider_name .. " user: ", error)
            completion_callback()
            self.plugin.kanisync_ui.ephemeralMessage(
                T(_("Could not retrieve %1 user"), provider_name)
            )
            return
        end
        self.plugin[user_field] = user
        self.plugin.settings:saveSetting(user_field, user):flush()
        completion_callback()
        self.plugin.kanisync_ui.ephemeralMessage(
            T(_("Connected as %1"), user.name)
        )
    end)
end

return Auth
