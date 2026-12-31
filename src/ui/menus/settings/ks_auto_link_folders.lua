local UIManager = require("ui/uimanager")
local ConfirmBox = require("ui/widget/confirmbox")
local PathChooser = require("ui/widget/pathchooser")
local Device = require("device")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")

local AutoLinkFolders = {}

---@param plugin Kanisync
---@param auto_link { folders: string[], enabled_providers: Providers[] }
local function autoLinkProvidersMenu(plugin, auto_link)
    local providers = auto_link.enabled_providers
    local menu = {}
    for provider_index = 1, #Constants.PROVIDERS do
        local provider = Constants.PROVIDERS[provider_index]
        table.insert(menu, {
            text = Constants.PROVIDER_NAMES[provider],
            checked_func = function()
                for selected_index = 1, #providers do
                    if providers[selected_index] == provider then
                        return true
                    end
                end
                return false
            end,
            callback = function()
                local new_providers = {}
                local found = false
                for selected_index = 1, #providers do
                    local selected = providers[selected_index]
                    if selected == provider then
                        found = true
                    else
                        new_providers[#new_providers + 1] = selected
                    end
                end
                if not found then
                    new_providers[#new_providers + 1] = provider
                end
                providers = new_providers
                auto_link.enabled_providers = providers
                plugin.settings:saveSetting("auto_link", auto_link):flush()
            end,
        })
    end
    return menu
end

---@param plugin Kanisync
function AutoLinkFolders.autoLinkFoldersMenu(plugin)
    local auto_link = plugin:getAutoLink()
    local folders = auto_link.folders
    local menu = {
        {
            text = _("Providers"),
            sub_item_table = autoLinkProvidersMenu(plugin, auto_link),
        },
        {
            text = _("Add auto-link folder"),
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                UIManager:show(PathChooser:new {
                    path = G_reader_settings:readSetting("home_dir") or Device.home_dir,
                    select_directory = true,
                    select_file = false,
                    show_files = false,
                    onConfirm = function(path)
                        for folder_index = 1, #folders do
                            if folders[folder_index] == path then return end
                        end
                        table.insert(folders, path)
                        plugin.settings:saveSetting("auto_link", auto_link):flush()
                        touchmenu_instance.item_table = AutoLinkFolders.autoLinkFoldersMenu(plugin)
                        touchmenu_instance:updateItems()
                    end,
                })
            end,
        }
    }

    for folder_index = 1, #folders do
        local selected_folder = folders[folder_index]
        table.insert(menu, {
            text = ffiUtil.basename(selected_folder),
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                UIManager:show(ConfirmBox:new {
                    text = T(_("Remove auto-link folder?\n%1"), selected_folder),
                    ok_text = _("Remove"),
                    ok_callback = function()
                        for current_index = 1, #folders do
                            if folders[current_index] == selected_folder then
                                table.remove(folders, current_index)
                                plugin.settings:saveSetting("auto_link", auto_link):flush()
                                touchmenu_instance.item_table = AutoLinkFolders.autoLinkFoldersMenu(plugin)
                                touchmenu_instance:updateItems()
                                return
                            end
                        end
                    end,
                })
            end,
        })
    end

    return menu
end

return AutoLinkFolders
