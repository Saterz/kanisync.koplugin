local http = require("socket.http")
--local https = require("ssl.https")
local ltn12 = require("ltn12")
local JSON = require("rapidjson")

local Constants = require("ks_constants")
local Helpers = require("ks_helpers")

---@class OAuth
---@field session_id string?
---@field polling_secret string?
local OAuth = {}
OAuth.__index = OAuth

---@return OAuth
function OAuth:new()
    local obj = setmetatable({}, self)
    return obj
end

---@param provider string
---@return boolean success
---@return string? error_message
---@return string? pairing_code
function OAuth:createSession(provider)
    if provider ~= "anilist" and provider ~= "mal" then
        return false, "Unknown provider: " .. tostring(provider)
    end

    local response_chunks = {}

    local res, code = http.request({
        url = Constants.OAUTH_BRIDGE_SERVER_URL .. "/session/new?provider=" .. provider,
        method = "POST",
        sink = ltn12.sink.table(response_chunks)
    })

    if not res then
        return false, "Network error: " .. tostring(code)
    end

    local response_string = table.concat(response_chunks)
    local success, decoded = pcall(JSON.decode, response_string)

    if tonumber(code) ~= 200 then
        local message = success and type(decoded) == "table" and decoded.error or nil
        return false, "OAuth bridge returned HTTP " .. tostring(code)
            .. (message and (": " .. message) or "")
    end

    if success and type(decoded) == "table" then
        local result = Helpers:normalizeJsonNull(decoded)
        if not result then
            return false, "OAuth bridge returned an invalid response"
        end

        self.session_id = result.session_id
        self.polling_secret = result.polling_secret
        return true, nil, result.pairing_code
    else
        return false, "Error decoding JSON. HTTP Code: " .. tostring(code)
    end
end

---Polls the OAuth bridge for the tokens of the active session.
---Returns `nil, nil` while the user has not completed authorization yet.
---@return { access_token: string, refresh_token: string? }? tokens
---@return string? error_message
function OAuth:pollSession()
    if not self.session_id or not self.polling_secret then
        return nil, "No active OAuth session"
    end

    local response_chunks = {}

    local res, code = http.request({
        url = Constants.OAUTH_BRIDGE_SERVER_URL .. "/session/" .. self.session_id .. "/retrieve",
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.polling_secret,
        },
        sink = ltn12.sink.table(response_chunks),
    })

    if not res then
        return nil, "Network error: " .. tostring(code)
    end

    local response_string = table.concat(response_chunks)
    local success, decoded = pcall(JSON.decode, response_string)

    if tonumber(code) ~= 200 then
        local message = success and type(decoded) == "table" and decoded.error or nil
        return nil, "OAuth bridge returned HTTP " .. tostring(code)
            .. (message and (": " .. message) or "")
    end

    -- An empty 200 body means the user has not completed authorization yet.
    if response_string == "" then
        return nil, nil
    end

    if success and type(decoded) == "table" then
        local result = Helpers:normalizeJsonNull(decoded)
        if not result or not result.access_token then
            return nil, "OAuth bridge returned an invalid response"
        end

        self.session_id = nil
        self.polling_secret = nil

        return {
            access_token = result.access_token,
            refresh_token = result.refresh_token,
        }, nil
    else
        return nil, "Error decoding JSON. HTTP Code: " .. tostring(code)
    end
end

return OAuth
