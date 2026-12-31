---@meta

---The reading status of a media entry in a user's list.
---@alias ReadingStatus "CURRENT"|"COMPLETED"|"PAUSED"|"DROPPED"|"PLANNING"|"REPEATING"

---The publication format of a media item.
---@alias MediaFormat "MANGA"|"NOVEL"|"ONE_SHOT"|"DOUJINSHI"

---The scoring system a user has configured on their account.
---@alias ScoreFormat "POINT_3"|"POINT_5"|"POINT_10"|"POINT_10_DECIMAL"|"POINT_100"

---A calendar date without a time component.
---@class FuzzyDate
---@field year? integer The year.
---@field month? integer The month (1-12).
---@field day? integer The day of the month (1-31).

---A user's list entry for a media item.
---@class MediaListEntry
---@field id? integer The provider-specific list entry ID, when available.
---@field mediaId integer The ID of the media this entry belongs to.
---@field status? ReadingStatus The reading status of the entry.
---@field score? number The user's score for the media.
---@field chaptersProgress? integer The number of chapters read.
---@field volumesProgress? integer The number of volumes read.
---@field repeat? integer The number of times the media has been reread.
---@field notes? string The user's personal notes for the entry.
---@field startedAt? FuzzyDate The date the user started reading.
---@field completedAt? FuzzyDate The date the user completed reading.
---@field updatedAt? string The timestamp of the last update.

---A media item (manga, novel, etc.) returned by a provider.
---@class Media
---@field id integer The provider-specific media ID.
---@field title { userPreferred?: string, english?: string, romaji?: string, native?: string } The media's titles.
---@field format? MediaFormat The publication format.
---@field chapters? integer The total number of chapters.
---@field volumes? integer The total number of volumes.
---@field startDate? FuzzyDate The date the media started publishing.
---@field coverImage? { medium?: string } The media's cover images.
---@field isAdult? boolean Whether the media is adult content.
---@field inLibrary? boolean Whether the media is in the user's library.
---@field mediaListEntry? MediaListEntry The user's list entry, when the media is in their library.

---The authenticated user's account information.
---@class User
---@field id integer The provider-specific user ID.
---@field name string The user's display name.
---@field scoreFormat ScoreFormat The user's configured scoring system.

---Values used to create or update a media list entry.
---@alias MediaListUpdateValues { chaptersProgress?: integer, volumesProgress?: integer, score?: number, notes?: string, status?: ReadingStatus, repeat_count?: integer, startedAt?: FuzzyDate, completedAt?: FuzzyDate }
