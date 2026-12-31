local UIManager = require("ui/uimanager")
local ConfirmBox = require("ui/widget/confirmbox")
local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")
local NoteDialog = require("ui/dialogs/ks_note_dialog")
local ScoreDialog = require("ui/dialogs/ks_score_dialog")
local Progress = require("ui/dialogs/ks_progress")
local SearchDialog = require("ui/dialogs/ks_search_dialog")
local Messages = require("ui/ks_messages")
local DatesMenu = require("ui/menus/ks_dates_menu")
local ProviderClient = require("ks_provider_client")
local StatusMenu = require("ui/menus/ks_status_menu")
local getStatusLabel = StatusMenu.getStatusLabel

---@class EntryMenu
local EntryMenu = {}
EntryMenu.__index = EntryMenu

---@param plugin Kanisync
---@param provider Providers
---@return EntryMenu
function EntryMenu:new(plugin, provider)
    local obj = setmetatable({}, self)
    obj:init(plugin, provider)
    return obj
end

---@param plugin Kanisync
---@param provider Providers
function EntryMenu:init(plugin, provider)
    self.plugin = plugin
    self.provider = provider
    self.provider_client = ProviderClient:new(plugin, provider)
end

function EntryMenu:manageEntry()
    local saved_media = self.plugin.media_cache:getSavedMediaFromBook(self.provider)
    if not saved_media then
        return
    end

    local saved_media_list_entry = saved_media.media_list_entry
    local provider_name = Constants.PROVIDER_NAMES[self.provider]

    local hasNotes = saved_media_list_entry.notes ~= nil and saved_media_list_entry.notes ~= ""
    local hasScore = saved_media_list_entry.score ~= nil
    return {
        {
            text = _("Pull changes"),
            callback = function()
                NetworkMgr:runWhenOnline(function()
                    local media, error = self.provider_client:pull(saved_media.id)
                    if error or not media then
                        Messages.ephemeralMessage(error or T(_("%1 returned an invalid response."), provider_name))
                        return
                    end
                    Messages.ephemeralMessage(T(_("Changes pulled from %1."), provider_name))
                end)
            end
        },
        {
            text = _("Progress"),
            sub_item_table = Progress.progressMenu(self.plugin, saved_media)
        },
        {
            text = saved_media_list_entry.status and
                T(_("Reading status: %1"), getStatusLabel(saved_media_list_entry.status)) or
                _("Reading status: Not in library"),
            sub_item_table = StatusMenu.updateStatusMenu(self.plugin, saved_media)
        },
        {
            text = hasNotes and _("Edit note") or _("Add note"),
            callback = function()
                NoteDialog.show(self.plugin, saved_media, saved_media_list_entry, hasNotes)
            end
        },
        {
            text = saved_media_list_entry.score
                and T(
                    _("Score: %1 / %2"),
                    saved_media_list_entry.score,
                    self.plugin.score_formats[
                    self.plugin[self.provider .. "_user"].scoreFormat
                    ].maximum
                )
                or _("Score: Not rated"),
            callback = function()
                ScoreDialog.show(self.plugin, saved_media, saved_media_list_entry, hasScore)
            end
        },
        {
            text = _("Dates read"),
            sub_item_table = DatesMenu.datesReadMenu(self.plugin, saved_media)
        },
        {
            text = _("Change linked book"),
            keep_menu_open = false,
            callback = function()
                NetworkMgr:runWhenOnline(function()
                    SearchDialog.searchDialog("", function(query)
                        self.plugin:linkBookToProvider(self.provider, query)
                    end)
                end)
            end,
        },
        {
            text = _("Unlink book"),
            callback = function()
                UIManager:show(ConfirmBox:new {
                    text = T(
                        _(
                            'Unlink "%1" from this book?\n\nThis only removes the local link. The entry and reading progress on %2 will not be deleted.'),
                        saved_media.title, provider_name),
                    ok_text = _("Unlink"),
                    ok_callback = function()
                        self.plugin:unlinkBook(self.provider)
                        Messages.ephemeralMessage(_("Book unlinked"))
                    end,
                })
            end
        },
    }
end

return EntryMenu
