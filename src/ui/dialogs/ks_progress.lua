local UIManager = require("ui/uimanager")
local SpinWidget = require("ui/widget/spinwidget")
local DoubleSpinWidget = require("ui/widget/doublespinwidget")
local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")
local Messages = require("ui/ks_messages")
local ProviderClient = require("ks_provider_client")

local Progress = {}

---@param plugin Kanisync
---@param saved_media SavedMedia
function Progress.progressMenu(plugin, saved_media)
    local media_list_entry = saved_media.media_list_entry
    local provider_client = ProviderClient:new(plugin, saved_media.provider)

    local chapter_text = saved_media.chapters
        and T("Chapter %1 of %2", media_list_entry.chapters_progress, saved_media.chapters)
        or T("Chapter %1", media_list_entry.chapters_progress)
    local volume_text = saved_media.volumes
        and T("Volume %1 of %2", media_list_entry.volumes_progress, saved_media.volumes)
        or T("Volume %1", media_list_entry.volumes_progress)

    local function updateProgressSpinWidget(title_text, unit, value, value_max, callback)
        return SpinWidget:new {
            title_text = _(title_text),
            value = value,
            value_min = 0,
            value_max = value_max or math.huge,
            value_step = 1,
            value_hold_step = 10,
            unit = _(unit),
            ok_text = _("Set"),
            callback = callback
        }
    end

    local menu = {
        {
            text = _(chapter_text),
            callback = function()
                local dialog = updateProgressSpinWidget("Chapter progress", "chapters",
                    media_list_entry.chapters_progress, saved_media.chapters, function(spin)
                        NetworkMgr:runWhenOnline(function()
                            local result, error = provider_client:push(media_list_entry.id, saved_media.id,
                                { chaptersProgress = spin.value })
                            if error or not result then
                                Messages.ephemeralMessage(error or T(_("%1 returned an invalid response."), Constants.PROVIDER_NAMES[saved_media.provider]))
                                return
                            end
                            Messages.ephemeralMessage(_("Updated chapter progress"))
                        end)
                    end)
                UIManager:show(dialog)
            end
        },
        {
            text = _(volume_text),
            callback = function()
                local dialog = updateProgressSpinWidget("Volume progress", "volumes",
                    media_list_entry.volumes_progress, saved_media.volumes, function(spin)
                        NetworkMgr:runWhenOnline(function()
                            local result, error = provider_client:push(media_list_entry.id, saved_media.id,
                                { volumesProgress = spin.value })
                            if error or not result then
                                Messages.ephemeralMessage(error or T(_("%1 returned an invalid response."), Constants.PROVIDER_NAMES[saved_media.provider]))
                                return
                            end
                            Messages.ephemeralMessage(_("Updated volume progress"))
                        end)
                    end)
                UIManager:show(dialog)
            end
        }
    }

    return menu
end

---@param plugin Kanisync
---@param saved_media SavedMedia
---@param progress_scope
---| "both"
---| "chapter"
---| "volume"
---@param close_callback? function
function Progress.progressUpdatePrompt(plugin, saved_media, progress_scope, close_callback)
    local media_list_entry = saved_media.media_list_entry
    local provider_client = ProviderClient:new(plugin, saved_media.provider)

    local function updateProgress(values)
        NetworkMgr:runWhenOnline(function()
            local result, error = provider_client:push(media_list_entry.id, saved_media.id, values)
            if error or not result then
                Messages.ephemeralMessage(error or T(_("%1 returned an invalid response."), Constants.PROVIDER_NAMES[saved_media.provider]))
                return
            end
            Messages.ephemeralMessage(_("Updated reading progress"))
        end)
    end

    local widget
    if progress_scope == "both" then
        widget = DoubleSpinWidget:new {
            title_text = T(_("Linked to %1. Update progress?"), saved_media.title),

            left_text = _("Chapter progress"),
            left_value = media_list_entry.chapters_progress,
            left_min = 0,
            left_max = saved_media.chapters or math.huge,
            left_step = 1,
            left_hold_step = 10,

            right_text = _("Volume progress"),
            right_value = media_list_entry.volumes_progress,
            right_min = 0,
            right_max = saved_media.volumes or math.huge,
            right_step = 1,
            right_hold_step = 10,

            ok_text = _("Set"),

            callback = function(chapter_progress, volume_progress)
                updateProgress({ chaptersProgress = chapter_progress, volumesProgress = volume_progress })
            end,
            close_callback = close_callback,
        }
    elseif progress_scope == "chapter" then
        widget = SpinWidget:new {
            title_text = _("Update chapter progress"),

            value = media_list_entry.chapters_progress,
            value_min = 0,
            value_max = saved_media.chapters or math.huge,
            value_step = 1,
            value_hold_step = 10,
            precision = "%d",
            unit = _("chapters"),

            ok_text = _("Update"),

            callback = function(spin)
                updateProgress({ chaptersProgress = spin.value })
            end,
            close_callback = close_callback,
        }
    elseif progress_scope == "volume" then
        widget = SpinWidget:new {
            title_text = _("Update volume progress"),

            value = media_list_entry.volumes_progress,
            value_min = 0,
            value_max = saved_media.volumes or math.huge,
            value_step = 1,
            value_hold_step = 10,
            precision = "%d",
            unit = _("volumes"),

            ok_text = _("Update"),

            callback = function(spin)
                updateProgress({ volumesProgress = spin.value })
            end,
            close_callback = close_callback,
        }
    end
    if widget then
        UIManager:show(widget)
    end
end

return Progress
