local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local T = ffiUtil.template
local _ = require("gettext")

local Constants = require("ks_constants")
local Messages = require("ui/ks_messages")
local QRDialog = require("ui/dialogs/ks_qr_dialog")

local OAuthLogin = {}

---Starts an OAuth login flow and shows a pairing dialog.
---@param options {
---  oauth: OAuth,
---  provider: "anilist" | "mal",
---  title: string,
---  on_success?: fun(tokens: { access_token: string, refresh_token: string? }),
---  check_interval?: number,
--- }
function OAuthLogin.login(options)
    local oauth = options.oauth
    local provider = options.provider
    local on_success = options.on_success
    local check_interval = options.check_interval or 5

    local success, error_message, pairing_code = oauth:createSession(provider)

    if not success and error_message then
        Messages.ephemeralMessage(error_message)
        return
    end

    if not pairing_code then
        Messages.ephemeralMessage("Missing pairing code")
        return
    end

    local dialog

    local function getToken()
        local tokens, poll_error = oauth:pollSession()
        if poll_error then
            if string.find(poll_error, "No active OAuth session") then
                UIManager:unschedule(getToken)
                UIManager:close(dialog)
                Messages.ephemeralMessage(poll_error)
                return
            end
            Messages.ephemeralMessage(poll_error)
            UIManager:unschedule(getToken)
            UIManager:scheduleIn(check_interval, getToken)
            return
        end
        if not tokens then
            UIManager:unschedule(getToken)
            UIManager:scheduleIn(check_interval, getToken)
            return
        end
        UIManager:unschedule(getToken)
        UIManager:close(dialog)
        if on_success then
            on_success(tokens)
        end
    end

    dialog = QRDialog:new {
        title = options.title,
        qr_text = Constants.OAUTH_BRIDGE_SERVER_URL,
        text = T(_("Visit %1\nPairing code: %2"), Constants.OAUTH_BRIDGE_SERVER_URL .. "/device", pairing_code),
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:unschedule(getToken)
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = _("Check authorization"),
                    callback = getToken,
                },
            },
        },
    }
    UIManager:show(dialog)
    UIManager:scheduleIn(check_interval, getToken)
end

return OAuthLogin
