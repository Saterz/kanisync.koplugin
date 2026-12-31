local UIManager = require("ui/uimanager")
local InputDialog = require("ui/widget/inputdialog")
local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")
local Messages = require("ui/ks_messages")
local ProviderClient = require("ks_provider_client")

local NoteDialog = {}

---@param plugin Kanisync
---@param saved_media SavedMedia
---@param media_list_entry SavedMediaListEntry
---@param hasNotes boolean
function NoteDialog.show(plugin, saved_media, media_list_entry, hasNotes)
    local provider_client = ProviderClient:new(plugin, saved_media.provider)
    local search_query = media_list_entry.notes
    local dialog
    dialog = InputDialog:new {
        title = hasNotes and _("Edit note") or _("Add note"),
        description = hasNotes and _("Edit your personal note for this entry.") or _("Add a personal note to this entry."),
        input = search_query,
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = _("Submit"),
                    is_enter_default = true,
                    callback = function()
                        local query = dialog:getInputText()
                        UIManager:close(dialog)
                        NetworkMgr:runWhenOnline(function()
                            local result, error = provider_client:push(media_list_entry.id, saved_media.id,
                                { notes = query })
                            if error or not result then
                                Messages.ephemeralMessage(error or T(_("%1 returned an invalid response."), Constants.PROVIDER_NAMES[saved_media.provider]))
                                return
                            end
                            Messages.ephemeralMessage(_("Updated personal note"))
                        end)
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return NoteDialog
