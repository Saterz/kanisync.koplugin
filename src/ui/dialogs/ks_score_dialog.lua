local UIManager = require("ui/uimanager")
local InputDialog = require("ui/widget/inputdialog")
local SpinWidget = require("ui/widget/spinwidget")
local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")
local Messages = require("ui/ks_messages")
local ProviderClient = require("ks_provider_client")

local ScoreDialog = {}

---@param plugin Kanisync
---@param saved_media SavedMedia
---@param media_list_entry SavedMediaListEntry
---@param hasScore boolean
function ScoreDialog.show(plugin, saved_media, media_list_entry, hasScore)
    local provider_client = ProviderClient:new(plugin, saved_media.provider)

    local user = plugin[saved_media.provider .. "_user"]
    local user_score_format_name = user and user.scoreFormat
    local user_score_format = plugin.score_formats[user_score_format_name]
    if not user_score_format then
        Messages.ephemeralMessage(_("Unable to determine your score format."))
        return
    end

    local function saveScore(score)
        NetworkMgr:runWhenOnline(function()
            local result, error = provider_client:push(media_list_entry.id, saved_media.id,
                { score = score })
            if error or not result then
                Messages.ephemeralMessage(error or
                T(_("%1 returned an invalid response."), Constants.PROVIDER_NAMES[saved_media.provider]))
                return
            end
            Messages.ephemeralMessage(_("Updated score"))
        end)
    end

    local uses_spin_widget = user_score_format_name == "POINT_3"
        or user_score_format_name == "POINT_5"
        or user_score_format_name == "POINT_10"
    if uses_spin_widget then
        UIManager:show(SpinWidget:new {
            title_text = hasScore and _("Edit score") or _("Add score"),
            info_text = T(_("%1 (%2-%3)"), user_score_format.label, user_score_format.minimum, user_score_format.maximum),
            value = media_list_entry.score or user_score_format.minimum,
            value_min = user_score_format.minimum,
            value_max = user_score_format.maximum,
            value_step = user_score_format.step,
            value_hold_step = user_score_format.step,
            precision = "%d",
            ok_text = _("Save"),
            callback = function(spin)
                saveScore(spin.value)
            end,
        })
        return
    end

    local dialog
    dialog = InputDialog:new {
        title = hasScore and _("Edit score") or _("Add score"),
        description = T(_("Enter a %1 score from %2 to %3."), user_score_format.label, user_score_format.minimum, user_score_format.maximum),
        input = hasScore and tostring(media_list_entry.score) or "",
        input_type = "number",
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
                    text = _("Save"),
                    is_enter_default = true,
                    callback = function()
                        local score = tonumber(dialog:getInputText())
                        local valid_step = score and math.abs(score / user_score_format.step
                            - math.floor(score / user_score_format.step + 0.5)) < 0.000001
                        if not valid_step or score < user_score_format.minimum or score > user_score_format.maximum then
                            Messages.ephemeralMessage(T(_("Enter a score from %1 to %2 in increments of %3."),
                                user_score_format.minimum, user_score_format.maximum, user_score_format.step))
                            return
                        end
                        UIManager:close(dialog)
                        saveScore(score)
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return ScoreDialog
