local _ = require("gettext")

local Providers = {}

---@param plugin Kanisync
local function AniListMenu(plugin)
    local connect_title = plugin.auth:hasToken("anilist") and _("Reconnect to AniList") or _("Connect to AniList")
    return {
        {
            text = connect_title,
            keep_menu_open = true,
            callback = function()
                plugin.api.anilist:login(function(tokens)
                    plugin.auth:setToken("anilist", tokens.access_token)
                end)
            end,
        },
    }
end

---@param plugin Kanisync
local function MALMenu(plugin)
    local connect_title = plugin.auth:hasToken("mal") and _("Reconnect to MyAnimeList") or _("Connect to MyAnimeList")
    return {
        {
            text = connect_title,
            keep_menu_open = true,
            callback = function()
                plugin.api.mal:login(function(tokens)
                    plugin.auth:setToken("mal", tokens.access_token, tokens.refresh_token)
                end)
            end,
        },
    }
end

---@param plugin Kanisync
function Providers.providersMenu(plugin)
    local menu = {}

    table.insert(menu, {
        text = _("AniList"),
        sub_item_table = AniListMenu(plugin),
    })
    table.insert(menu, {
        text = _("MyAnimeList"),
        sub_item_table = MALMenu(plugin),
    })

    return menu
end

return Providers
