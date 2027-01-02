# MovieGeek agent guide

MovieGeek is a SwiftUI app for discovering films through their cast and crew, managing a watchlist, and recording individual viewings. See [README.md](README.md) for user flows and screenshots.

## Build and test

Use Xcode 27, Swift 6 with complete strict concurrency, and the shared `MovieGeek` scheme. The app targets iOS 26+ on iPhone and iPad. It uses Apple frameworks and has no third-party packages. Xcode synchronizes the source folders, so put new Swift files in the appropriate target directory.

Run these commands from the repository root. Substitute an available iOS simulator if needed.

```sh
xcodebuild -project MovieGeek.xcodeproj -scheme MovieGeek -showdestinations
destination='platform=iOS Simulator,name=iPhone 17'

# Build the app
xcodebuild -project MovieGeek.xcodeproj -scheme MovieGeek -destination "$destination" build

# Run the Swift Testing unit tests
xcodebuild -project MovieGeek.xcodeproj -scheme MovieGeek -destination "$destination" \
  test -only-testing:MovieGeekTests

# Run a focused XCUITest
xcodebuild -project MovieGeek.xcodeproj -scheme MovieGeek -destination "$destination" \
  test -only-testing:MovieGeekUITests/MovieFlowTests/testRewatchAndDeleteOneViewing

# Run both test targets
xcodebuild -project MovieGeek.xcodeproj -scheme MovieGeek -destination "$destination" test
```

Run tests that cover the behavior you changed. For UI changes, check the affected flow in the simulator and preserve accessibility labels and identifiers. Use synthetic fixtures for screenshots and tests.

- `MovieGeekTests/` uses Swift Testing. Inject a `Catalog.Transport` for TMDB responses and use temporary files and isolated defaults for persistence tests.
- `MovieGeekUITests/MovieFlowTests.swift` uses XCTest. Its Debug launch helper passes `-uiTesting` and `-resetUITests` and supplies `fixture/3/...` responses. Omit the reset flag when testing a relaunch. Tests have their own Keychain account, defaults and library file. No real TMDB token is needed.
- UI tests use an in-memory reminder scheduler. For changes to notification handling, also follow [Check notification launches](README.md#check-notification-launches) to exercise the system delegate from the background and on cold launch.

## Where to work

App sources are in `MovieGeek/`. Follow the existing SwiftUI and Observation patterns. Keep view state local and shared library mutations on the main actor.

| Area | Starting points |
| --- | --- |
| App entry, tabs, token validation and Keychain | `MovieGeekApp.swift`, `TokenView.swift`, `SettingsView.swift` |
| TMDB requests and models | `Catalog.swift`, `Movies.swift`, `People.swift` |
| Home, search and pagination | `ExploreView.swift`, `PagedResults.swift` |
| Movie and person details, shared credits | `MovieDetail.swift`, `PersonDetail.swift`, `Collaborators.swift`, `RelatedMovies.swift` |
| Library, viewing history and ratings | `MovieLists.swift`, `MovieListEditor.swift`, `WatchedView.swift` |
| Stats, chart navigation and ranking | `ViewingStats.swift`, `StatsView.swift`, `StatsChart.swift`, `ViewingStatsTests.swift` |
| Watching, local reminders and notification actions | `WatchingButton.swift`, `WatchingReminders.swift`, `MovieGeekApp.swift`, `ExploreView.swift` |
| Shared artwork, poster recovery and colors | `Components.swift`, `MoviePoster.swift` |
| CSV files, import preview and merge | `MovieCSV.swift`, `SettingsView.swift`, `MovieLists.swift` |

## Behavior to preserve

- Keep the dark cinema background, blurple accent, Dynamic Type support and adaptive layouts. Home shows the watchlist outside search. Watched, Stats and Settings have separate navigation stacks.
- Stats works from local history in newest-first order. Filter by date watched before grouping. Include rewatches in activity and all scored viewings in rating statistics. Rank each movie once by its latest personal rating in the selected period. Keep chart counts and their corresponding lists in sync.
- Automatic search waits 500 ms after at least two trimmed characters. Explicit keyboard submission supports one-character titles. Only query the active scope and respect task cancellation.
- Use TMDB IDs for identity. Group filmographies by department. Find related requires **all** selected people in any role and excludes the starting movie.
- Validate a replacement TMDB read token before saving it. Disconnect removes the token and keeps both lists. Keep tokens, personal CSVs and real viewing data out of source control, logs and test fixtures. Send only catalog queries and IDs to TMDB, never personal notes, ratings or viewing dates.
- A movie can have one bookmark and many viewings. Each viewing has a stable UUID and calendar date, even when two screenings share a day. Watched shows one row per movie with its latest viewing and count.
- Logging a new viewing consumes the current bookmark and retains its note. Editing a viewing preserves any later bookmark. Editing a bookmark preserves its save timestamp. Keep ratings and reviews optional. Selecting 7 manually offers 6, 7 or 8. Imported ratings bypass the prompt.
- Keep the main Watched button a direct path to logging. Its chevron offers **Watching now**. Explain the purpose before requesting notification permission on first use. Schedule one local reminder per movie at runtime plus 30 minutes, with a three-hour fallback. Snoozing adds 30 minutes and preserves the original start date.
- Home shows active Watching sessions above the watchlist. Persist them in local defaults independently of pending notifications. Delivery, dismissal, relaunch and editing a past viewing must preserve the session. Only a successful new viewing or explicit cancellation clears it.
- Finish the notification response callback exactly once on the main actor. UIKit can restore the scene synchronously during completion. Keep movie action haptics disabled after the observed delay opening a movie on iPhone. Test first-tap performance on hardware before reintroducing them.
- Keep writes to `MovieLibrary.json` atomic. Protect unreadable libraries from being overwritten. For imports, validate all selected files before preview, save only after confirmation, skip existing UUIDs and duplicate bookmarks, and preserve active bookmarks when importing history.
- Import runs offline. Use `MoviePoster` wherever a movie appears, including unsaved results and editors. Movie details share their existing response through `PosterLoader`. Resolve missing paths lazily by TMDB movie ID and fill gaps across viewings and bookmarks without overwriting edits. Keep TV artwork separate from movie IDs.

## When formats or behavior change

Keep the exact MovieGeek CSV headers, quoting, dates and reversible spreadsheet escaping in sync across `MovieCSV.swift`, `MovieGeekTests/MovieCSVTests.swift` and [the conversion prompt](MovieGeek-Conversion-Prompt.md). Test round trips, repeat imports and malformed files. Update the README for user-visible changes.

Keep shared agent instructions here. `CLAUDE.md` imports this file.
