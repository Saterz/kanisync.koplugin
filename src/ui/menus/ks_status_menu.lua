local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")
local Messages = require("ui/ks_messages")
local ProviderClient = require("ks_provider_client")

local StatusMenu = {}

local statuses = {
    { text = _("Reading"),   value = "CURRENT" },
    { text = _("Planning"),  value = "PLANNING" },
    { text = _("Completed"), value = "COMPLETED" },
    { text = _("On hold"),   value = "PAUSED" },
    { text = _("Dropped"),   value = "DROPPED" },
}

local function getStatusLabel(value)
    for status_index = 1, #statuses do
        local status = statuses[status_index]
        if status.value == value then
            return status.text
        end
    end
    return value
end

---@param plugin Kanisync
---@param saved_media SavedMedia
function StatusMenu.updateStatusMenu(plugin, saved_media)
    local media_list_entry = saved_media.media_list_entry
    local provider_client = ProviderClient:new(plugin, saved_media.provider)

    ---@type table
    local status_items = {}
    ---@type ReadingStatus
    local selected_status = media_list_entry.status
    for status_index = 1, #statuses do
        local status = statuses[status_index]
        table.insert(status_items, {
            text = _(status.text),
            radio = true,
            checked_func = function()
                return selected_status == status.value
            end,
            callback = function()
                selected_status = status.value
            end
        })
    end

    table.insert(status_items, {
        text = _("Save"),
        callback = function()
            NetworkMgr:runWhenOnline(function()
                local result, error = provider_client:push(media_list_entry.id, saved_media.id,
                    { status = selected_status })
                if error or not result then
                    Messages.ephemeralMessage(error or T(_("%1 returned an invalid response."), Constants.PROVIDER_NAMES[saved_media.provider]))
                    return
                end
                Messages.ephemeralMessage(_("Updated reading status"))
            end)
        end
    })

    return status_items
end

StatusMenu.getStatusLabel = getStatusLabel

return StatusMenu
