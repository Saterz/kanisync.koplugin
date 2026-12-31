local _ = require("gettext")

local Messages = require("ui/ks_messages")
local SettingsMenu = require("ui/menus/settings/ks_settings_menu")
local Providers = require("ui/menus/ks_providers")

local MainMenu = {}

---@param plugin Kanisync
function MainMenu.main_menu(plugin)
    local menu = {}

    table.insert(menu, {
        text = _("Providers"),
        sub_item_table = Providers.providersMenu(plugin),
    })
    table.insert(menu, {
        text = _("Settings"),
        sub_item_table = SettingsMenu.settingsMenu(plugin)
    })
    table.insert(menu, {
        text = _("About"),
        keep_menu_open = true,
        callback = function()
            Messages.about(plugin)
        end,
    })

    return menu
end

return MainMenu
