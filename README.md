# MovieGeek

A native SwiftUI movie browser for iPhone and iPad. Built with Xcode 27 and Swift 6, targeting iOS 26 and later. No third-party packages.

![Home with search and watchlist, Watched, Stats and Settings](Screenshots/Preview.png)

Simulator previews use sample data and local copies of TMDB artwork.

## Run

1. Open `MovieGeek.xcodeproj` and select the **MovieGeek** scheme.
2. Choose an iPhone or iPad simulator and press **⌘R**. For a physical device, choose your development team in Signing & Capabilities.
3. On first launch, paste your **API Read Access Token** from [TMDB API settings](https://www.themoviedb.org/settings/api) without the Bearer prefix. Tap **Continue**. An internet connection is required to validate the token.
4. On **Home**, pick a movie from your watchlist or tap **Search movies or people** to reveal **Movies** and **People**. Type at least two characters and pause for half a second to search. For a one-character title like **M**, press **Search** on the keyboard. Switching the search type keeps your query. Cancel the search to return to your watchlist.
5. Tap a poster to see movie details, filmmakers and cast. Tap a name in the filmmaker credits, a cast portrait or a person in the full cast list to open their profile.

## Search results

![The watchlist bookmark changes to an eye after saving a viewing. The original note appears below the review.](Screenshots/Search.png)

In movie search and related results, a bookmark at the top of a poster means the movie is on your watchlist. An eye means you’ve watched it. Movies in both lists show both icons.

## Watchlist and Watched

![The watchlist form, the seventh-star prompt and a confirmed 7/10](Screenshots/Lists.png)

On a movie page, tap **Watchlist** to add an optional note about why you want to see the movie, then tap **Save to watchlist**. Tap **Watched** to record a viewing. The date defaults to today and can be changed. Both the review and star rating are optional.

Choose a score from 1 to 10. Tapping the seventh star invites you to take a moment to reconsider how you felt about the movie. Select **Choose 6**, **Keep 7** or **Choose 8**. Use the × beside the score to clear any rating. Tap **Save as watched** when ready.

The home screen shows your watchlist when you’re outside search. Select **Newest first** or **Oldest first** to sort by the date you saved each movie. The app remembers your choice. Editing a note preserves the saved date. Removing a movie and adding it again starts a new date.

The **Watched** tab shows one row per movie, ordered by the latest viewing date. Each row shows the most recent viewing’s date, optional score and review, plus a count such as **×3** for rewatches. On the movie page, use **Watch again** to record a new viewing. Tap any row in **Viewing history** to edit that date, rating or review, or to delete just that viewing. Multiple screenings on the same day are separate entries, with the most recently logged one first.

**Save as watched** removes the current bookmark and attaches its note to the new viewing. To read it, open that viewing in the movie’s history. Add the movie back to your watchlist whenever you want to see it again. Editing an existing viewing leaves any newer bookmark in place. You can also touch and hold a poster or Watched row to access the list actions.

MovieGeek keeps both lists on this device and never sends notes, viewing dates or personal ratings to TMDB. Version 1.1 uses the same `MovieLibrary.json` file as version 1.0. Your watchlist and viewing history carry over when you update.

## Stats

Open **Stats** to explore your viewing history. **All time** shows a bar for each year you logged a movie. Choose a year to see all twelve months. The selector uses the date watched, so a film released in 1980 and watched in 2026 appears under 2026.

- **Viewings** includes rewatches. **Unique films** counts each TMDB movie ID once. **Avg. rating** averages all the personal scores you gave in that period. Tap a number or a bar to see the entries behind it.
- **Your Top rated** previews up to five films using your latest rating for each film in the selected period. An unrated rewatch leaves an earlier score in that period eligible. The most recent rating wins a tie. Tap a poster for movie details or **See all** for the full ranking.
- **Your ratings** counts every scored viewing. **Blue Seven** shows the percentage of those ratings that were 7/10. Tap it to revisit those movies.

Calculations work offline for both imported and manually logged viewings. When you’re online, Stats looks up missing posters as films appear in **Your Top rated** or any Stats list. Opening a movie also fills in missing posters across your library using the artwork returned with its details.

## Watching now

![Watching menu, first-use explanation and active reminder](Screenshots/Watching.png)

When you start a movie, tap the chevron beside **Watched** or **Watch again** and choose **Watching now**. The main button still opens the viewing form directly. MovieGeek schedules one local reminder for the movie’s runtime plus 30 minutes, or three hours from the start if the runtime is unavailable. Starting a reminder leaves your watchlist and viewing history unchanged.

MovieGeek uses notifications only for these movie reminders. The first time you choose **Watching now**, the app explains the reminder and shows the expected time. **Continue** opens the iOS permission request. **Not now** leaves permission undecided. If you decline in iOS, you can enable notifications later in Settings.

Home shows **Watching** above the watchlist while you have movies in progress. MovieGeek stores these movies on your device, so clearing a notification, closing the viewing form or restarting the app keeps them available. Tap a movie in Watching to log it, or use its menu to **Stop watching** without adding a viewing.

On the movie page, tap **Watching** to log the movie early or use its chevron to cancel the reminder. Saving a new viewing removes that movie from Watching and clears its reminder. Editing an existing viewing leaves it in place.

Tap the notification or choose **Mark as watched** to open the viewing form with the date you started the movie. You can change the date before saving. **Remind me in 30 minutes** postpones the check-in.

## Find related movies

![Selecting Denis Villeneuve and Timothée Chalamet from Dune Part Two to find Dune](Screenshots/Related.png)

This simulator preview uses sample credits, a sample result and local copies of TMDB artwork.

On a movie page, tap **Find related**. Select one or more people from the full cast and crew. Use **Cast** or **Crew** to narrow the list, or filter by name, character or job. Tap a selected name at the bottom to remove it.

Tap **Show movies** to find other movies that credit everyone selected, in any role. The current movie is excluded. Go back to adjust the selection. Filtering and selecting people use the credits already loaded for the movie. The app sends one [TMDB Discover request](https://developer.themoviedb.org/reference/discover-movie) per results page.

## People

![People search, a filmography and movie credits in the simulator](Screenshots/People.png)

This preview uses a short example filmography and local copies of TMDB artwork. The app retrieves credits and images from TMDB.

Search results show a portrait, department and familiar titles when available. Opening a person from search or movie credits loads the same profile. The app requests their details and combined movie and TV credits together. Only the selected search type sends a request.

The filmography groups work by department with the newest releases first. A movie can appear under several departments. Each row lists the character or job, including multiple roles on the same title. Use **All roles** to filter by department. Tap a movie to open it in MovieGeek or follow a TV link to TMDB.

## Settings

MovieGeek saves a validated token in Keychain on this device. Later launches open directly to your watchlist. MovieGeek loads the list locally and requests poster images from TMDB. Open the **Settings** tab and select **Change API token** to replace the token. MovieGeek checks the new token with TMDB before saving it. **Disconnect** removes the saved token and returns to setup. It preserves both movie lists.

### MovieGeek CSV import and export

![Viewing history, Settings and the import preview](Screenshots/Rewatches.png)

Open **Settings → Export movies** and save either list to Files. Save both to back up your full library. These are UTF-8 CSVs with stable entry IDs. Each row includes the TMDB movie ID, title, release year, TMDB link, poster path and community score when available. The API token is excluded. Treat exports as personal data because they contain your notes and reviews.

- **MovieGeek-Watched.csv** contains one row per viewing with its own UUID, calendar date (YYYY-MM-DD), optional personal rating out of 10, review and original watchlist note. Newest viewings come first.
- **MovieGeek-Watchlist.csv** contains one row per bookmarked movie with its UUID, UTC save timestamp and optional watchlist note. It uses your selected sort order.

Open **Settings → Import MovieGeek CSV** to select either or both files. MovieGeek checks the whole selection on device, then shows proposed additions and a duplicate count. Confirm to save everything in one operation or cancel to leave the library unchanged. A malformed file stops the entire import. The import itself runs offline and trusts the supplied TMDB movie IDs.

MovieGeek checks for missing posters wherever a movie appears, including search results, filmographies, related movies, Watching, Stats and the list editors. It reuses known poster paths and looks up missing ones by TMDB movie ID as you browse. Opening movie details also supplies artwork from the same request that loads credits.

Recovered paths fill in missing artwork for all viewings and bookmarks of that movie, including previously imported entries. Browsing alone never adds a movie to your library. If TMDB has no poster, MovieGeek keeps the placeholder and skips repeat poster lookups for that movie during the session. Network failures can retry the next time you see the movie.

Import keeps existing data. A known entry UUID is skipped, as is any bookmark for an already bookmarked movie. New viewing UUIDs are independent, even for the same movie on the same date. Importing historical viewings preserves active bookmarks. Keep the IDs unchanged to avoid duplicating viewings when you import the same data again.

To prepare data from another file, use the [MovieGeek conversion prompt](MovieGeek-Conversion-Prompt.md). It includes both exact headers, samples and validation rules. The app accepts only these MovieGeek CSV layouts. For spreadsheet safety, MovieGeek adds an apostrophe before potentially executable text and doubles a leading apostrophe. The importer reverses this escaping.

Queries go to TMDB and results use English-language metadata. This setup is designed for personal development. Before distributing to other users, arrange appropriate rights for the data and artwork and use a backend for any shared service credentials.

## Test

Use **⌘U** in Xcode with the Debug configuration. The tests exercise token validation, storage across launches, disconnecting, the home watchlist, saved dates and sort order, movie and person searches, credit grouping, role filtering, shared movie searches, tab navigation, independent rewatches, notes, viewing dates, rating choices and CSV import and export, including the conversion prompt examples. Reminder tests cover timing, permission decisions, cancellation, postponement and opening the viewing form. UI tests use simulated TMDB responses, a separate Keychain entry, isolated movie lists and an in-memory notification scheduler. No real token or notification permission is required for testing.

### Check notification launches

Use a normal app build with notifications enabled to exercise the iOS delegate. In a simulator-only test copy you can shorten the trigger interval in `WatchingReminder.request(now:)` to 15 seconds.

1. Choose **Watching now**, send MovieGeek to the background and tap the banner. Check that the viewing form opens and stays open.
2. Cancel the form and confirm the movie is still under **Watching** on Home. Stop watching from the row menu.
3. Start another reminder, terminate the app before it fires, then tap the notification. Check that the same form opens with the original start date. Save the viewing and confirm the movie leaves Watching and appears in Watched.
4. On an iPhone, repeat from the Lock Screen. Also try clearing the alert and reopening MovieGeek manually. The movie should still be available on Home.

If the app exits, match the tap time to a MovieGeek crash report in Xcode’s device logs. Check the faulting thread for the notification response callback and UIKit scene restoration.

## Credits

This product uses the TMDB API but is not endorsed or certified by TMDB.

Movie metadata and imagery come from [The Movie Database](https://www.themoviedb.org/). Each title links to its TMDB page.
