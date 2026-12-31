local DataStorage = require("datastorage")

local settings_dir = DataStorage:getSettingsDir() .. "/Kanisync"
local cache_dir = DataStorage:getDataDir() .. "/cache/Kanisync"

local Constants = {
    LEGACY_SETTINGS_PATH = DataStorage:getSettingsDir() .. "/kanisync_settings.lua",
    SETTINGS_DIR = settings_dir,
    SETTINGS_PATH = settings_dir .. "/settings.lua",

    CACHE_DIR = cache_dir,
    ANILIST_CACHE_PATH = cache_dir .. "/anilist.lua",
    MAL_CACHE_PATH = cache_dir .. "/mal.lua",

    ANILIST_TOKEN_PATH = settings_dir .. "/anilist_token.key",
    MAL_CREDENTIALS_PATH = settings_dir .. "/mal_credentials.json",

    ANILIST_API_URL = "https://graphql.anilist.co",
    MAL_API_URL = "https://api.myanimelist.net/v2",

    OAUTH_BRIDGE_SERVER_URL = "http://localhost:5173",

    SCORE_FORMATS = {
        POINT_100 = {
            minimum = 0,
            maximum = 100,
            step = 1,
            label = "100-point",
        },
        POINT_10_DECIMAL = {
            minimum = 0,
            maximum = 10,
            step = 0.1,
            label = "10-point decimal",
        },
        POINT_10 = {
            minimum = 0,
            maximum = 10,
            step = 1,
            label = "10-point",
        },
        POINT_5 = {
            minimum = 0,
            maximum = 5,
            step = 1,
            label = "5-star",
        },
        POINT_3 = {
            minimum = 0,
            maximum = 3,
            step = 1,
            label = "3-point smiley",
        },
    },

    ---@type Providers[]
    PROVIDERS = {"anilist", "mal"},
    PROVIDER_NAMES = {
        anilist = "AniList",
        mal = "MyAnimeList",
    },
}

return Constants
