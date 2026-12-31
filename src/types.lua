---@meta

---@alias Providers "anilist"|"mal"

---A user's list entry as persisted in the Kanisync cache.
---@class SavedMediaListEntry
---@field id? integer The provider-specific list entry ID, when available.
---@field status? ReadingStatus The reading status of the entry.
---@field score? number The user's score for the media.
---@field notes? string The user's personal notes for the entry.
---@field chapters_progress integer The number of chapters read.
---@field volumes_progress integer The number of volumes read.
---@field started_at? FuzzyDate The date the user started reading.
---@field completed_at? FuzzyDate The date the user completed reading.

---A media item and the user's list entry, as persisted in the Kanisync cache.
---@class SavedMedia
---@field id integer The provider-specific media ID.
---@field title string The media's display title.
---@field format? MediaFormat The publication format.
---@field chapters? integer The total number of chapters.
---@field volumes? integer The total number of volumes.
---@field start_date? FuzzyDate The date the media started publishing.
---@field media_list_entry SavedMediaListEntry The user's list entry.
---@field provider Providers The provider the media belongs to.
