---@class ProviderClient
---@field plugin Kanisync
---@field provider Providers
---@field providerFunc MyAnimeListAPI|AniListAPI
local ProviderClient = {}
ProviderClient.__index = ProviderClient

---@param plugin Kanisync
---@param provider Providers
---@return ProviderClient
function ProviderClient:new(plugin, provider)
    local obj = setmetatable({}, self)
    obj:init(plugin, provider)
    return obj
end

---@param plugin Kanisync
---@param provider Providers
function ProviderClient:init(plugin, provider)
    self.plugin = plugin
    self.provider = provider
    self.providerFunc = self.plugin.api[provider]
end

---@param query string
---@return Media[]|nil media_list
---@return string|nil error
function ProviderClient:search(query)
    return self.providerFunc:searchMedia(query)
end

---@param media_id integer
---@return Media|nil media
---@return string|nil error
function ProviderClient:pull(media_id)
    local media, error = self.providerFunc:getMedia(media_id)
    if error or not media then
        return nil, error
    end
    self.plugin.media_cache:saveMediaToBook(media, self.provider)
    return media
end

---@param list_entry_id? integer
---@param media_id integer
---@param values MediaListUpdateValues
---@return MediaListEntry|nil entry
---@return string|nil error
function ProviderClient:push(list_entry_id, media_id, values)
    local entry, error = self.providerFunc:updateMediaList(list_entry_id, media_id, values)
    if error or not entry then
        return nil, error
    end
    self.plugin.media_cache:saveMediaListEntryToBook(entry, self.provider)
    return entry
end

return ProviderClient
