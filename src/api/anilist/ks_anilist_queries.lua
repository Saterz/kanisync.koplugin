return {
    GET_MEDIA = [[
    query ($id: Int!, $isAdult: Boolean) {
      Media(id: $id, type: MANGA, isAdult: $isAdult) {
        id
        isAdult
        title {
          userPreferred
          romaji
          english
          native
        }
        format
        chapters
        volumes
        startDate {
          day
          month
          year
        }
        coverImage {
          medium
        }
        mediaListEntry {
          id
          mediaId
          status
          score
          progress
          progressVolumes
          repeat
          notes
          startedAt {
            year
            month
            day
          }
          completedAt {
            year
            month
            day
          }
          createdAt
          updatedAt
        }
      }
    }
    ]],

    SEARCH_MEDIA = [[
    query ($search: String!, $isAdult: Boolean) {
      Page(page: 1, perPage: 15) {
        media(search: $search, type: MANGA, isAdult: $isAdult, sort: SEARCH_MATCH) {
          id
          isAdult
          title {
            userPreferred
            romaji
            english
            native
          }
          format
          chapters
          volumes
          startDate {
            day
            month
            year
          }
          coverImage {
            medium
          }
          mediaListEntry {
            id
            mediaId
            status
            score
            progress
            progressVolumes
            repeat
            notes
            startedAt {
              year
              month
              day
            }
            completedAt {
              year
              month
              day
            }
            createdAt
            updatedAt
          }
        }
      }
    }
    ]],

    GET_USER = [[
    query {
      Viewer {
        id
        name
        mediaListOptions {
          scoreFormat
        }
      }
    }
    ]],

    UPDATE_MEDIA_LIST = [[
    mutation UpdateMediaListEntry(
      $listEntryId: Int
      $mediaId: Int
      $status: MediaListStatus
      $score: Float
      $progress: Int
      $progressVolumes: Int
      $repeat: Int
      $notes: String
      $startedAt: FuzzyDateInput
      $completedAt: FuzzyDateInput
    ) {
      SaveMediaListEntry(
        id: $listEntryId
        mediaId: $mediaId
        status: $status
        score: $score
        progress: $progress
        progressVolumes: $progressVolumes
        repeat: $repeat
        notes: $notes
        startedAt: $startedAt
        completedAt: $completedAt
      ) {
        id
        mediaId
        status
        score
        progress
        progressVolumes
        repeat
        notes
        startedAt {
          year
          month
          day
        }
        completedAt {
          year
          month
          day
        }
        createdAt
        updatedAt
      }
    }
    ]]
}
