--[[
A KOReader plugin to sync your reading progress with AniList

@module koplugin.Kanisync
]]

-- local Dispatcher = require("dispatcher")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local LuaSettings = require("luasettings")
local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local _ = require("gettext")

local Auth = require("ks_auth")
local Constants = require("ks_constants")
local KanisyncUI = require("ks_ui")
local KanisyncAPI = require("ks_api")
local MediaCache = require("ks_media_cache")
local ProviderClient = require("ks_provider_client")

---@class Kanisync
---@field ui table KOReader UI instance injected by PluginLoader
---@field fullname string
---@field description string
---@field version string The plugin's version imported from the `_meta.lua` file
local Kanisync = WidgetContainer:extend {
    name = "kanisync",
    is_doc_only = false,
}

-- function Kanisync:onDispatcherRegisterActions()
--     Dispatcher:registerAction()
--

function Kanisync.migrateSettings()
    local settings_file = io.open(Constants.SETTINGS_PATH, "rb")

    if settings_file then
        settings_file:close()
    else
        local legacy_settings_file = io.open(Constants.LEGACY_SETTINGS_PATH, "rb")

        if legacy_settings_file then
            local content = legacy_settings_file:read("*a")
            legacy_settings_file:close()

            local new_settings_file = assert(io.open(Constants.SETTINGS_PATH, "wb"))
            new_settings_file:write(content)
            new_settings_file:close()

            local success, err = os.remove(Constants.LEGACY_SETTINGS_PATH)
            if not success then
                logger.warn("Kanisync | Could not delete legacy settings file during migration" .. tostring(err))
            end
        end
    end

    local anilist_token_file = io.open(Constants.ANILIST_TOKEN_PATH, "rb")
    if anilist_token_file then
        anilist_token_file:close()
    else
        local settings = LuaSettings:open(Constants.SETTINGS_PATH)
        local anilist_api_key = settings:readSetting("anilist_token")
        if anilist_api_key then
            local new_anilist_token_file = assert(io.open(Constants.ANILIST_TOKEN_PATH, "wb"))
            new_anilist_token_file:write(anilist_api_key)
            new_anilist_token_file:close()
            settings:delSetting("anilist_token"):flush()
        end
    end
end

function Kanisync:init()
    -- self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)

    -- ReaderUI registers built-in modules and plugins before running post-init
    -- callbacks. Wait until then so both Kanisync and ReaderStatus are present
    -- in ReaderUI's event-handler list.
    self.ui:registerPostInitCallback(function()
        self:prioritizeEndOfBookHandler()
    end)

    if lfs.attributes(Constants.SETTINGS_DIR, "mode") ~= "directory" then
        assert(lfs.mkdir(Constants.SETTINGS_DIR))
    end
    if lfs.attributes(Constants.CACHE_DIR, "mode") ~= "directory" then
        assert(lfs.mkdir(Constants.CACHE_DIR))
    end
    self.migrateSettings()
    self.settings = LuaSettings:open(Constants.SETTINGS_PATH)
    self.media_cache = MediaCache:new(self)

    self.auth = Auth:new(self)

    self.anilist_token = self.auth:getToken("anilist")
    local mal_credentials = self.auth:getMALCredentials()
    self.mal_token = mal_credentials and mal_credentials.access_token or nil

    self.kanisync_ui = KanisyncUI:new(self)
    self.score_formats = Constants.SCORE_FORMATS

    local filter_adult_content =
        self.settings:readSetting("filter_adult_content")

    if filter_adult_content == nil then
        filter_adult_content = true
    end

    self.api = KanisyncAPI:new(self.anilist_token, mal_credentials, filter_adult_content)

    self.anilist_user = self.settings:readSetting("anilist_user")
    self.mal_user = self.settings:readSetting("mal_user")
end

function Kanisync:addToMainMenu(menu_items)
    menu_items.kanisync = {
        text = _("Kanisync"),
        sorting_hint = "tools",
        sub_item_table_func = function()
            return self.kanisync_ui:main_menu()
        end
    }
end

function Kanisync:isBookOpen()
    return self.ui.document and true or false
end

---@return { folders: string[], enabled_providers: Providers[] }
function Kanisync:getAutoLink()
    local auto_link = self.settings:readSetting("auto_link")
    if type(auto_link) ~= "table" then
        auto_link = {}
    end
    if type(auto_link.folders) ~= "table" then
        auto_link.folders = {}
    end
    if type(auto_link.enabled_providers) ~= "table" then
        auto_link.enabled_providers = {}
        for provider_index, provider in ipairs(Constants.PROVIDERS) do
            auto_link.enabled_providers[provider_index] = provider
        end
    end
    return auto_link
end

function Kanisync:getAutoLinkFolders()
    return self:getAutoLink().folders
end

---@return Providers[]
function Kanisync:getAutoLinkProviders()
    return self:getAutoLink().enabled_providers
end


---@return SavedMedia?
function Kanisync:getFirstSavedMedia()
    local links = self.media_cache:getBookLinks()
    if not links then
        return nil
    end
    for provider in pairs(links) do
        local saved_media = self.media_cache:getSavedMediaFromBook(provider)
        if saved_media then
            return saved_media
        end
    end
    return nil
end

-- ReaderUI dispatches events to its modules in array order. Place Kanisync
-- immediately before ReaderStatus so we can prompt before an end action closes
-- the current document. `onEndOfBook` resumes ReaderStatus after the prompt.
function Kanisync:prioritizeEndOfBookHandler()
    local status_index
    local plugin_index
    for module_index, module in ipairs(self.ui) do
        if module == self.ui.status then
            status_index = module_index
        elseif module == self then
            plugin_index = module_index
        end
    end

    if not status_index or not plugin_index or plugin_index < status_index then
        return
    end

    -- KOReader's status module may leave the document on EndOfBook. Removing
    -- Kanisync does not change status_index because plugins are registered
    -- after ReaderStatus, so inserting at that index places us directly before it.
    table.remove(self.ui, plugin_index)
    table.insert(self.ui, status_index, self)
end

---@return { title: string?, metadata_title: string?, authors: string?, series: string?, series_index: number?, language: string?, keywords: string?, description: string?, filepath: string, pages: number }
function Kanisync:getCurrentBookDetails()
    local props = self.ui.doc_props
    local file = self.ui.document.file

    return {
        title = props.display_title,
        metadata_title = props.title,
        authors = props.authors,
        series = props.series,
        series_index = props.series_index,
        language = props.language,
        keywords = props.keywords,
        description = props.description,
        filepath = file,
        pages = self.ui.document:getPageCount(),
    }
end

---@param provider Providers
---@param search_query? string
---@param on_complete? fun()
function Kanisync:linkBookToProvider(provider, search_query, on_complete)
    local completed = false
    local function complete()
        if completed then
            return
        end
        completed = true
        if on_complete then
            on_complete()
        end
    end

    local function search(refined_query)
        local book_details = self:getCurrentBookDetails()

        local query = refined_query
            or book_details.series
            or book_details.metadata_title
            or book_details.title

        if not query or query:match("^%s*$") then
            self.kanisync_ui.ephemeralMessage(_("No title was found in the book metadata."))
            complete()
            return
        end

        local loading_widget = self.kanisync_ui.showMessage(_("Loading..."))

        local function select_callback(media)
            local saved_media = self.media_cache:saveMediaToBook(media, provider)
            self.kanisync_ui:progressUpdatePrompt(saved_media, "both", complete)
        end

        local function search_callback(refined_query2)
            search(refined_query2)
        end

        local function cover_loader(cover_url)
            return self.api.downloadImage(cover_url)
        end

        local function on_loading_complete()
            UIManager:close(loading_widget)
        end
        UIManager:tickAfterNext(function()
            local media_list, error = ProviderClient:new(self, provider):search(query)

            if not media_list then
                UIManager:close(loading_widget)
                self.kanisync_ui.ephemeralMessage(error or _("An error occurred while fetching the media list."))
                complete()
                return
            end

            if #media_list == 1 then
                local media = media_list[1]
                self.kanisync_ui.previewMedia(media, function()
                    self.kanisync_ui.mediaChooser(media_list, query, select_callback, search_callback, cover_loader,
                        on_loading_complete, complete)
                end, select_callback, cover_loader)
                on_loading_complete()
                return
            end

            self.kanisync_ui.mediaChooser(
                media_list,
                query,
                select_callback,
                search_callback,
                cover_loader,
                on_loading_complete,
                complete
            )
        end)
    end

    search(search_query)
end

---@param provider Providers
function Kanisync:unlinkBook(provider)
    if not self:isBookOpen() then
        return
    end
    local links = self.media_cache:getBookLinks()
    if not links then
        return
    end
    links[provider] = nil
    if next(links) then
        self.ui.doc_settings:saveSetting("kanisync", links):flush()
    else
        self.ui.doc_settings:delSetting("kanisync"):flush()
    end
end

function Kanisync:getTocEntry(location)
    local reader_toc = self.ui.toc
    if not reader_toc or not location then
        return nil, nil
    end

    local toc_index = reader_toc:getTocIndexByPage(location, true)
    if not toc_index then
        return nil, nil
    end

    return reader_toc.toc[toc_index], toc_index
end

function Kanisync:initializeCurrentTocEntry()
    local reader_toc = self.ui.toc
    if not reader_toc then
        return
    end

    local location

    if self.ui.rolling then
        -- Reflowable document, such as an EPUB.
        location = self.ui.document:getXPointer()
    elseif self.ui.paging then
        -- Fixed-page document, such as a PDF or CBZ.
        location = self.ui.paging.current_page
    end

    if not location then
        return
    end

    local current_entry, current_index = self:getTocEntry(location)
    if not current_entry or not current_index then
        return
    end

    self.current_toc_index = current_index
end

function Kanisync:onReaderReady()
    self:initializeCurrentTocEntry()
    self.end_of_book_handled = false

    local document = self.ui.document
    local file = document and ffiUtil.realpath(document.file)
    if not file then
        return
    end

    local should_auto_link = false
    local folders = self:getAutoLinkFolders()
    for folder_index = 1, #folders do
        local folder = folders[folder_index]
        if type(folder) == "string"
            and (folder == "/" or file:sub(1, #folder + 1) == folder .. "/") then
            should_auto_link = true
            break
        end
    end
    if not should_auto_link then return end

    local providers = {}
    for _, provider in ipairs(self:getAutoLinkProviders()) do
        if self.auth:hasToken(provider) then
            providers[#providers + 1] = provider
        end
    end
    if #providers == 0 then
        return
    end

    UIManager:nextTick(function()
        NetworkMgr:runWhenOnline(function()
            if not self.ui.document or self.ui.document ~= document then
                return
            end
            local function linkNext(index)
                if index > #providers then
                    return
                end
                local provider = providers[index]
                if self.media_cache:getSavedMediaFromBook(provider) then
                    linkNext(index + 1)
                    return
                end
                self:linkBookToProvider(provider, nil, function()
                    linkNext(index + 1)
                end)
            end
            linkNext(1)
        end)
    end)
end

local function isChapterTocEntry(toc_entry)
    if type(toc_entry) ~= "table" or type(toc_entry.title) ~= "string" then
        return false
    end

    local NON_CHAPTER_TITLES = {
        ["cover"] = true,
        ["front cover"] = true,
        ["back cover"] = true,
        ["title page"] = true,
        ["half title"] = true,
        ["copyright"] = true,
        ["copyright page"] = true,
        ["legal notice"] = true,
        ["publication information"] = true,
        ["publishing information"] = true,
        ["imprint"] = true,
        ["table of contents"] = true,
        ["contents"] = true,
        ["navigation"] = true,
        ["colophon"] = true,
        ["credits"] = true,
        ["dedication"] = true,
        ["acknowledgments"] = true,
        ["acknowledgements"] = true,
        ["author's note"] = true,
        ["translator's note"] = true,
        ["editor's note"] = true,
        ["about the author"] = true,
        ["about the translator"] = true,
        ["about the publisher"] = true,
        ["about j-novel club"] = true,
        ["bibliography"] = true,
        ["references"] = true,
        ["glossary"] = true,
        ["index"] = true,
        ["footnotes"] = true,
        ["endnotes"] = true,
        ["character list"] = true,
        ["character profiles"] = true,
        ["cast of characters"] = true,
        ["map"] = true,
        ["maps"] = true,
        ["illustrations"] = true,
        ["color illustrations"] = true,
        ["afterword"] = true,
    }

    local title = toc_entry.title:lower():gsub("^%s+", ""):gsub("%s+$", "")

    if NON_CHAPTER_TITLES[title] then
        return false
    end

    return true
end

function Kanisync:handleChapterChange(toc_entry)
    if not isChapterTocEntry(toc_entry) then
        return
    end

    local saved_media = self:getFirstSavedMedia()
    if not saved_media then
        return
    end

    self.kanisync_ui:progressUpdatePrompt(
        saved_media,
        "chapter"
    )
end

function Kanisync:handleLocationChange(location)
    if not self.ui.toc or not location then
        return
    end

    local current_entry, current_index = self:getTocEntry(location)
    if not current_entry then
        return
    end

    local previous_index = self.current_toc_index
    self.current_toc_index = current_index
    if not previous_index or previous_index == current_index then
        return
    end

    if current_index > previous_index then
        self:handleChapterChange(current_entry)
    end
end

function Kanisync:onPageUpdate(pageno)
    self:handleLocationChange(pageno)
end

function Kanisync:onPosUpdate(_, pageno)
    --[[
    XPointer is more accurate for reflowable documents because multiple
    TOC entries can appear on the same rendered page.
    ]]
    local xpointer = self.ui.document:getXPointer()
    self:handleLocationChange(xpointer or pageno)
end

function Kanisync:onTocReset()
    self.current_toc_index = nil

    --[[
    Using `UIManager:nextTick()` ensures KOReader has finished
    rebuilding the TOC before we query it.
    ]]
    UIManager:nextTick(function()
        self:initializeCurrentTocEntry()
    end)
end

function Kanisync:onEndOfBook()
    if self.end_of_book_handled then
        return
    end

    local saved_media = self:getFirstSavedMedia()
    if not saved_media then
        return
    end

    NetworkMgr:runWhenOnline(function()
        self.end_of_book_handled = true
        self.kanisync_ui:progressUpdatePrompt(saved_media, "both", function()
            if self.ui.status then
                self.ui.status:onEndOfBook()
            end
        end)
    end)

    -- Defer KOReader's configured end-of-document action until the prompt closes.
    return true
end

function Kanisync.deletePluginSettings()
    if lfs.attributes(Constants.SETTINGS_DIR, "mode") ~= "directory" then
        return true
    end
    return ffiUtil.purgeDir(Constants.SETTINGS_DIR)
end

return Kanisync
