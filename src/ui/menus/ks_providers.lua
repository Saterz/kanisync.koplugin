local NetworkMgr = require("ui/network/manager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template

local Constants = require("ks_constants")
local EntryMenu = require("ui/menus/ks_entry_menu")

local Providers = {}

---@param plugin Kanisync
---@param provider Providers
local function providerMenu(plugin, provider)
    local provider_name = Constants.PROVIDER_NAMES[provider]
    local menu = {}

    if plugin.auth:hasToken(provider) then
        local user = plugin[provider .. "_user"]
        if user then
            table.insert(menu, {
                text = T(_("Connected as %1"), user.name),
                enabled = false,
            })
        end
    end

    local connect_title = plugin.auth:hasToken(provider)
        and T(_("Reconnect to %1"), provider_name)
        or T(_("Connect to %1"), provider_name)
    table.insert(menu, {
        text = connect_title,
        keep_menu_open = true,
        callback = function()
            plugin.api[provider]:login(function(tokens)
                plugin.auth:setToken(provider, tokens.access_token, tokens.refresh_token)
            end)
        end,
    })

    if plugin.auth:hasToken(provider) and plugin:isBookOpen() then
        local saved_media = plugin.media_cache:getSavedMediaFromBook(provider)
        if saved_media then
            table.insert(menu, {
                text = T(_('Linked to "%1"'), saved_media.title),
                sub_item_table = EntryMenu:new(plugin, provider):manageEntry()
            })
        else
            table.insert(menu, {
                text = T(_("Link book to %1"), provider_name),
                keep_menu_open = false,
                callback = function()
                    NetworkMgr:runWhenOnline(function()
                        plugin:linkBookToProvider(provider)
                    end)
                end,
            })
        end
    end

    return menu
end

---@param plugin Kanisync
function Providers.providersMenu(plugin)
    local menu = {}

    for _, provider in ipairs(Constants.PROVIDERS) do
        table.insert(menu, {
            text = Constants.PROVIDER_NAMES[provider],
            sub_item_table = providerMenu(plugin, provider),
        })
    end

    return menu
end

return Providers
