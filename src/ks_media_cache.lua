local LuaSettings = require("luasettings")

local Constants = require("ks_constants")

---@class MediaCache
---@field plugin Kanisync
---@field caches { anilist: table, mal: table }
local MediaCache = {}
MediaCache.__index = MediaCache

---@param plugin Kanisync
---@return MediaCache
function MediaCache:new(plugin)
    local obj = setmetatable({}, self)
    obj.plugin = plugin
    obj.caches = {
        anilist = LuaSettings:open(Constants.ANILIST_CACHE_PATH),
        mal = LuaSettings:open(Constants.MAL_CACHE_PATH),
    }
    return obj
end

---@param entry MediaListEntry
---@return SavedMediaListEntry
local function buildUserListEntry(entry)
    return {
        id = entry.id,
        status = entry.status,
        score = entry.score,
        notes = entry.notes,
        chapters_progress = entry.chaptersProgress or 0,
        volumes_progress = entry.volumesProgress or 0,
        started_at = entry.startedAt,
        completed_at = entry.completedAt,
    }
end

---@return { [string]: integer }?
function MediaCache:getBookLinks()
    if not self.plugin:isBookOpen() then
        return nil
    end
    return self.plugin.ui.doc_settings:readSetting("kanisync")
end

---@param provider Providers
---@return SavedMedia?
function MediaCache:getSavedMediaFromBook(provider)
    local links = self:getBookLinks()
    if not links then
        return nil
    end

    local media_id = links[provider]
    if not media_id then
        return nil
    end

    local provider_media_cache = self.caches[provider]
    if not provider_media_cache then
        return nil
    end

    return provider_media_cache:readSetting(tostring(media_id))
end

---@param media Media
---@param provider Providers
---@return SavedMedia?
function MediaCache:saveMediaToBook(media, provider)
    if not self.plugin:isBookOpen() then
        return
    end

    local provider_media_cache = self.caches[provider]
    if not provider_media_cache then
        return
    end

    local titles = media.title
    local title = titles.userPreferred
        or titles.english
        or titles.romaji
        or titles.native
    local media_list_entry = media.mediaListEntry or {}

    ---@type SavedMedia
    local saved_media = {
        id = media.id,
        title = title,
        format = media.format,
        chapters = media.chapters,
        volumes = media.volumes,
        start_date = media.startDate,

        media_list_entry = buildUserListEntry(media_list_entry),

        provider = provider,
    }

    provider_media_cache:saveSetting(tostring(media.id), saved_media):flush()

    local links = self:getBookLinks() or {}
    links[provider] = media.id
    self.plugin.ui.doc_settings:saveSetting("kanisync", links):flush()

    return saved_media
end

---@param media_list_entry MediaListEntry
---@param provider Providers
function MediaCache:saveMediaListEntryToBook(media_list_entry, provider)
    local links = self:getBookLinks()
    if not links then
        return
    end

    local media_id = links[provider]
    if not media_id then
        return
    end

    local cache = self.caches[provider]
    if not cache then
        return
    end

    local key = tostring(media_id)

    ---@type SavedMedia
    local saved_media = cache:readSetting(key)
    if not saved_media then
        return
    end

    saved_media.media_list_entry = buildUserListEntry(media_list_entry)

    cache:saveSetting(key, saved_media):flush()
end

return MediaCache
