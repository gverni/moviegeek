import XCTest

@MainActor
final class MovieFlowTests: XCTestCase {
    private func launch(history: String? = nil) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-resetUITests"]
        let detail = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Dune", withExtension: "json"))
        app.launchEnvironment = [
            "fixture/3/authentication": #"{"success":true}"#,
            "fixture/3/search/movie": """
            {"results":[{"id":693134,"title":"Dune: Part Two","release_date":"2024-02-27"},
                        {"id":438631,"title":"Dune","release_date":"2021-09-15"}],"total_pages":1}
            """,
            "fixture/3/discover/movie": """
            {"results":[{"id":693134,"title":"Dune: Part Two"},{"id":438631,"title":"Dune","release_date":"2021-09-15"}],"total_pages":1}
            """,
            "fixture/3/movie/438631": #"{"id":438631,"title":"Dune","credits":{"crew":[],"cast":[]}}"#,
            "fixture/3/search/person": """
            {"results":[{"id":137427,"name":"Denis Villeneuve","known_for_department":"Directing",
                         "known_for":[{"title":"Arrival"},{"title":"Dune: Part Two"}]}],"total_pages":1}
            """,
            "fixture/3/person/137427": """
            {"id":137427,"name":"Denis Villeneuve","known_for_department":"Directing",
             "birthday":"1967-10-03","place_of_birth":"Québec, Canada",
             "combined_credits":{"cast":[{"media_type":"tv","id":123,"name":"Interview","character":"Self","episode_count":1}],
             "crew":[{"id":693134,"media_type":"movie","title":"Dune: Part Two","release_date":"2024-02-27","job":"Director","department":"Directing"},
                     {"id":329865,"media_type":"movie","title":"Arrival","release_date":"2016-11-10","job":"Director","department":"Directing"},
                     {"id":693134,"media_type":"movie","title":"Dune: Part Two","release_date":"2024-02-27","job":"Screenplay","department":"Writing"},
                     {"id":693134,"media_type":"movie","title":"Dune: Part Two","release_date":"2024-02-27","job":"Producer","department":"Production"}]}}
            """,
            "fixture/3/person/1190668": """
            {"id":1190668,"name":"Timothée Chalamet","known_for_department":"Acting",
             "combined_credits":{"cast":[{"media_type":"movie","id":693134,"title":"Dune: Part Two","character":"Paul Atreides"}],"crew":[]}}
            """,
            "fixture/3/movie/693134": try String(contentsOf: detail, encoding: .utf8)
        ]
        app.launchEnvironment["fixture/watched.csv"] = history
        app.launch()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 8))
        return app
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func submit(_ token: String, in app: XCUIApplication) {
        let input = app.secureTextFields.firstMatch
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        input.typeText(token)
        app.buttons["validate-token"].tap()
    }

    func testTokenRequired() throws {
        let app = try launch()
        capture("Setup")
        XCTAssertFalse(app.buttons["validate-token"].isEnabled)
        XCTAssertFalse(app.buttons["Done"].exists)
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        XCTAssertFalse(app.textFields.firstMatch.exists)
        submit("invalid", in: app)
        XCTAssertTrue(app.staticTexts["token-error"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields.firstMatch.exists)
        app.buttons["Clear token"].tap()
        submit("fixture", in: app)
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["movie-693134"].exists)
        XCTAssertFalse(app.staticTexts["Top rated"].exists)
        XCTAssertFalse(app.staticTexts["SPOTLIGHT"].exists)
        XCTAssertFalse(app.staticTexts["Popular now"].exists)
        capture("Home")
    }

    func testRelaunchAndDisconnect() throws {
        let app = try launch()
        submit("fixture", in: app)
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 8))
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Change API token"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["export-watched"].isEnabled)
        XCTAssertFalse(app.buttons["export-watchlist"].isEnabled)
        app.buttons["Change API token"].tap()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["validate-token"].isEnabled)
        submit("invalid", in: app)
        XCTAssertTrue(app.staticTexts["token-error"].waitForExistence(timeout: 5))
        app.buttons["Clear token"].tap()
        submit("fixture", in: app)
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 6))
        app.buttons["Settings"].tap()
        app.buttons["Disconnect"].tap()
        app.buttons["Disconnect and remove token"].tap()
        XCTAssertTrue(app.staticTexts["Connect to TMDB"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Settings"].exists)
    }

    func testWatchedAndExportTabs() throws {
        let app = try launch()
        submit("fixture", in: app)
        let watched = app.tabBars.buttons["Watched"]
        XCTAssertTrue(watched.waitForExistence(timeout: 6))
        watched.tap()
        XCTAssertTrue(app.staticTexts["No watched movies yet"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.staticTexts["No stats yet"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Home"].tap()
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("Dune\n")
        let movie = app.buttons["movie-693134"]
        XCTAssertTrue(movie.waitForExistence(timeout: 6))
        movie.tap()
        app.buttons["Add to watched"].tap()
        app.buttons["Save as watched"].tap()
        XCTAssertTrue(app.buttons["edit-viewing"].firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.buttons["stats-viewings"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["stats-viewings"].value as? String, "1")
        XCTAssertFalse(app.buttons["stats-average"].isEnabled)
        watched.tap()
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["export-watched"].isEnabled)
        XCTAssertFalse(app.buttons["export-watchlist"].isEnabled)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["movie-438631"].waitForExistence(timeout: 5))
        checkExport("Watched", in: app)
    }

    func testStatsPeriodsAndDrillDowns() throws {
        let history = """
        Viewing ID,TMDB ID,Title,Release year,TMDB URL,Poster path,TMDB score,Date watched,Rating out of 10,Review,Original watchlist note
        00000000-0000-0000-0000-000000000001,693134,Dune: Part Two,2024,,,8.1,2024-09-04,6,First viewing,
        00000000-0000-0000-0000-000000000002,438631,Dune,2021,,,7.8,2025-02-03,7,February viewing,
        00000000-0000-0000-0000-000000000003,693134,Dune: Part Two,2024,,,8.1,2025-04-21,9,Second viewing,
        00000000-0000-0000-0000-000000000004,438631,Dune,2021,,,7.8,2025-07-14,,Summer viewing,
        """
        let app = try launch(history: history)
        submit("fixture", in: app)
        let tab = app.descendants(matching: .any)["Stats"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 6))
        tab.tap()
        let viewings = app.buttons["stats-viewings"]
        XCTAssertTrue(viewings.waitForExistence(timeout: 6))
        XCTAssertEqual(viewings.value as? String, "4")
        XCTAssertEqual(app.buttons["stats-unique"].value as? String, "2")
        XCTAssertTrue(app.staticTexts["Your Top rated"].exists)
        capture("Stats all time")
        app.buttons["stats-year-bar-2024"].tap()
        let first = app.buttons["movie-693134"]
        let second = app.buttons["movie-438631"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertFalse(second.exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["stats-year-2025"].tap()
        XCTAssertTrue(app.buttons["stats-month-bar-2"].waitForExistence(timeout: 5))
        XCTAssertEqual(viewings.value as? String, "3")
        capture("Stats by month")
        app.buttons["stats-month-bar-2"].tap()
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertFalse(first.exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["stats-ranking"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertLessThan(first.frame.minY, second.frame.minY)
        app.navigationBars.buttons.firstMatch.tap()
        app.swipeUp()
        let seven = app.buttons["stats-blue-seven"]
        XCTAssertTrue(seven.waitForExistence(timeout: 5))
        capture("Personal ratings")
        app.buttons["stats-rating-bar-7"].tap()
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertFalse(first.exists)
        app.navigationBars.buttons.firstMatch.tap()
        seven.tap()
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.tap()
        XCTAssertTrue(app.buttons["Watch again"].waitForExistence(timeout: 5))
    }

    func testStatsLongHistory() throws {
        var history = "Viewing ID,TMDB ID,Title,Release year,TMDB URL,Poster path,TMDB score,Date watched,Rating out of 10,Review,Original watchlist note\n"
        let titles = ["Dune: Part Two", "Arrival", "Moon", "Heat", "Fargo", "Solaris"]
        for year in 2016...2025 {
            for month in 1...12 {
                for index in 0...((year + month) % 6) {
                    let title = titles[index]
                    let id = index == 0 ? 693134 : index
                    let day = String(format: "%d-%02d-%02d", year, month, 10 + index)
                    history += [UUID().uuidString, String(id), title, "", "", "", "", day,
                                String(10 - index), "", ""].joined(separator: ",") + "\n"
                }
            }
        }
        let app = try launch(history: history)
        submit("fixture", in: app)
        let tab = app.descendants(matching: .any)["Stats"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 6))
        tab.tap()
        let years = app.buttons["stats-years"]
        XCTAssertTrue(years.waitForExistence(timeout: 5))
        capture("Ten years")
        years.tap()
        app.buttons["2025"].firstMatch.tap()
        XCTAssertTrue(app.buttons["stats-month-bar-1"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["stats-viewings"].value as? String, "42")
        XCTAssertEqual(app.buttons["stats-unique"].value as? String, "6")
        capture("One year")
        app.buttons["stats-unique"].tap()
        XCTAssertTrue(app.buttons["movie-693134"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["stats-top-693134"].tap()
        XCTAssertTrue(app.buttons["Watch again"].waitForExistence(timeout: 5))
    }

    private func checkExport(_ list: String, in app: XCUIApplication) {
        app.tabBars.buttons["Settings"].tap()
        app.buttons["export-\(list.lowercased())"].tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForExistence(timeout: 20))
        let filename = app.textFields.matching(NSPredicate(format: "value BEGINSWITH %@", "MovieGeek-\(list)"))
        XCTAssertTrue(filename.firstMatch.waitForExistence(timeout: 5))
        capture("\(list) CSV in Files")
    }

    func testHomeSearchOnDemand() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        let watchlist = app.staticTexts["Watchlist"]
        let people = app.buttons["People"]
        XCTAssertTrue(watchlist.waitForExistence(timeout: 6))
        XCTAssertEqual(field.placeholderValue, "Search movies or people")
        XCTAssertFalse(people.exists)
        XCTAssertFalse(app.buttons["Movies"].exists)
        capture("Home before search")

        field.tap()
        XCTAssertTrue(people.waitForExistence(timeout: 3))
        XCTAssertFalse(watchlist.exists)
        people.tap()
        XCTAssertEqual(field.placeholderValue, "Search people")
        capture("People search")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(watchlist.waitForExistence(timeout: 3))
        XCTAssertFalse(people.exists)
        field.tap()
        XCTAssertTrue(app.buttons["Movies"].waitForExistence(timeout: 3))
        XCTAssertEqual(field.placeholderValue, "Search movies")
    }

    func testAutomaticSearchThresholdAndSingleCharacterSubmission() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let result = app.buttons["movie-693134"]
        field.typeText("D")
        XCTAssertFalse(result.waitForExistence(timeout: 1))
        field.typeText("u")
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(result.waitForNonExistence(timeout: 2))
        field.typeText("\n")
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["People"].exists)
        app.buttons["Clear search"].tap()
        XCTAssertTrue(result.waitForNonExistence(timeout: 2))
        field.tap()
        field.typeText("D ")
        XCTAssertFalse(result.waitForExistence(timeout: 1))
    }

    func testPersonSearchAndMovieLinks() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        app.buttons["People"].tap()
        field.typeText("Villeneuve\n")
        let director = app.buttons["person-137427"].firstMatch
        XCTAssertTrue(director.waitForExistence(timeout: 5))
        app.buttons["Movies"].tap()
        XCTAssertTrue(app.buttons["movie-693134"].waitForExistence(timeout: 5))
        XCTAssertFalse(director.exists)
        app.buttons["People"].tap()
        XCTAssertTrue(director.waitForExistence(timeout: 5))
        capture("People")
        director.tap()
        XCTAssertTrue(app.staticTexts["profile-137427"].waitForExistence(timeout: 5))
        let movie = app.buttons["credit-movie-693134"].firstMatch
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        capture("Filmography")
        app.buttons["role-filter"].tap()
        app.buttons["Writing (1)"].tap()
        XCTAssertTrue(app.buttons["credit-movie-329865"].waitForNonExistence(timeout: 3))
        movie.tap()
        XCTAssertTrue(app.staticTexts["Filmmakers"].waitForExistence(timeout: 5))
        capture("MovieLinks")
        director.tap()
        XCTAssertTrue(app.staticTexts["profile-137427"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["credit-movie-329865"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.swipeUp()
        app.buttons["person-1190668"].tap()
        XCTAssertTrue(app.staticTexts["profile-1190668"].waitForExistence(timeout: 5))
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        capture("Actor")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["See all"].tap()
        XCTAssertTrue(app.navigationBars["Cast"].waitForExistence(timeout: 5))
        app.buttons["person-1190668"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["profile-1190668"].waitForExistence(timeout: 5))
    }

    func testFindRelatedFromCastAndCrew() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Dune\n")
        let source = app.buttons["movie-693134"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()
        let find = app.buttons["Find related"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        find.tap()
        let show = app.buttons["show-related"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(show.isEnabled)
        app.buttons["select-person-137427"].tap()
        XCTAssertTrue(show.isEnabled)
        app.buttons["Cast"].tap()
        let filter = app.textFields["Filter by name or role"]
        filter.tap()
        filter.typeText("Paul")
        let actor = app.buttons["select-person-1190668"]
        XCTAssertTrue(actor.waitForExistence(timeout: 5))
        actor.tap()
        app.buttons["Clear filter"].tap()
        app.buttons["All"].tap()
        XCTAssertTrue(app.buttons["Remove Denis Villeneuve"].exists)
        XCTAssertTrue(app.buttons["Remove Timothée Chalamet"].exists)
        capture("Selected")
        show.tap()
        let match = app.buttons["movie-438631"]
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        XCTAssertFalse(source.exists)
        capture("Related")
        match.tap()
        XCTAssertTrue(app.staticTexts["Filmmakers"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        app.buttons["Remove Denis Villeneuve"].tap()
        XCTAssertTrue(show.isEnabled)
        app.buttons["Clear selection"].tap()
        XCTAssertFalse(show.isEnabled)
    }

    func testMovieNotesAndWatchedRating() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Dune\n")
        let movie = app.buttons["movie-693134"]
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        movie.tap()
        let bookmark = app.buttons["Add to watchlist"]
        XCTAssertTrue(bookmark.waitForExistence(timeout: 5))
        capture("Movie actions")
        bookmark.tap()
        let note = app.descendants(matching: .any)["movie-note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        capture("Watchlist note")
        note.tap()
        note.typeText("Recommended by Sam")
        app.buttons["Save to watchlist"].tap()
        XCTAssertTrue(app.buttons["Edit watchlist note"].waitForExistence(timeout: 5))
        app.buttons["Add to watched"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Edit watchlist note"].waitForExistence(timeout: 5))
        app.buttons["Add to watched"].tap()
        let dateOnly = app.buttons["Save as watched"]
        XCTAssertTrue(dateOnly.waitForExistence(timeout: 5))
        dateOnly.tap()
        let edit = app.buttons["edit-viewing"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertTrue(bookmark.exists)
        edit.tap()
        let save = app.buttons["Save changes"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        XCTAssertFalse(app.buttons["Clear rating"].exists)
        XCTAssertTrue(app.staticTexts["Recommended by Sam"].exists)
        XCTAssertTrue(app.datePickers.firstMatch.exists)
        for score in 1...10 {
            let star = app.buttons["rating-\(score)"]
            XCTAssertTrue(star.exists)
            XCTAssertTrue(star.isEnabled)
        }
        app.buttons["rating-10"].tap()
        app.buttons["Clear rating"].tap()
        XCTAssertFalse(app.buttons["Clear rating"].exists)
        for (action, score) in [("Choose 6", 6), ("Choose 8", 8), ("Keep 7", 7)] {
            app.buttons["rating-7"].tap()
            let choice = app.alerts["Are you sure it's a 7?"].buttons[action]
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            if score == 7 { capture("Seven prompt") }
            choice.tap()
            XCTAssertTrue(app.buttons["rating-\(score)"].isSelected)
        }
        capture("Watched")
        note.tap()
        note.typeText("Fantastic sound")
        save.tap()
        XCTAssertTrue(app.buttons["edit-viewing"].firstMatch.waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Your watchlist is empty"].waitForExistence(timeout: 8))
        XCTAssertFalse(movie.exists)
        app.tabBars.buttons["Watched"].tap()
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        XCTAssertTrue(movie.label.contains("Fantastic sound"))
        XCTAssertTrue(movie.label.contains(Date.now.formatted(.dateTime.day().month(.abbreviated).year())))
        capture("Watched history")
        movie.tap()
        app.buttons["edit-viewing"].firstMatch.tap()
        XCTAssertTrue(app.buttons["rating-7"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["rating-7"].isSelected)
        XCTAssertEqual(note.value as? String, "Fantastic sound")
        XCTAssertTrue(app.staticTexts["Recommended by Sam"].exists)
        app.buttons["Clear rating"].tap()
        app.buttons["Cancel"].tap()
        app.buttons["edit-viewing"].firstMatch.tap()
        XCTAssertTrue(app.buttons["rating-7"].isSelected)
    }

    func testWatchingPermissionAndReminder() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        field.typeText("Dune\n")
        let movie = app.buttons["movie-693134"]
        XCTAssertTrue(movie.waitForExistence(timeout: 6))
        movie.tap()
        let options = app.buttons["Watching options"]
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        let explanation = app.alerts["A reminder after the movie"]
        XCTAssertFalse(explanation.exists)
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Watching now")).firstMatch
        let active = app.buttons["Mark as watched"]
        let normal = app.buttons["Add to watched"]
        capture("Watched with chevron")
        options.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        capture("Watching menu")
        start.tap()
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        capture("Reminder explanation")
        explanation.buttons["Not now"].tap()
        XCTAssertTrue(normal.waitForExistence(timeout: 5))
        options.tap()
        start.tap()
        explanation.buttons["Continue"].tap()
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        capture("Watching now")
        options.tap()
        app.buttons["Cancel reminder"].tap()
        XCTAssertTrue(normal.waitForExistence(timeout: 5))
        options.tap()
        start.tap()
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        XCTAssertFalse(explanation.exists)
        active.tap()
        app.buttons["Save as watched"].tap()
        XCTAssertTrue(app.buttons["Watch again"].waitForExistence(timeout: 5))
        options.tap()
        start.tap()
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        app.buttons["edit-viewing"].firstMatch.tap()
        app.buttons["Save changes"].tap()
        XCTAssertTrue(active.waitForExistence(timeout: 5))

        // The fixture scheduler loses its requests on relaunch, just like a cleared banner.
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        let row = app.buttons["watching-693134"]
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        capture("Watching on Home")
        row.tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        app.buttons["Save as watched"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Your watchlist is empty"].waitForExistence(timeout: 8))
        XCTAssertFalse(row.exists)
    }

    func testRewatchAndDeleteOneViewing() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        field.typeText("Dune\n")
        let movie = app.buttons["movie-693134"]
        XCTAssertTrue(movie.waitForExistence(timeout: 6))
        movie.tap()
        app.buttons["Add to watched"].tap()
        app.buttons["rating-8"].tap()
        app.buttons["Save as watched"].tap()
        let again = app.buttons["Watch again"]
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        again.tap()
        XCTAssertFalse(app.buttons["Clear rating"].exists)
        app.buttons["rating-9"].tap()
        app.buttons["Save as watched"].tap()
        let history = app.buttons.matching(identifier: "edit-viewing")
        XCTAssertTrue(history.element(boundBy: 1).waitForExistence(timeout: 5))
        capture("Viewing history")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Watched"].tap()
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        XCTAssertTrue(movie.label.contains("Watched 2 times"))
        XCTAssertTrue(movie.label.contains("9 out of 10"))
        movie.tap()
        history.firstMatch.tap()
        XCTAssertTrue(app.buttons["rating-9"].isSelected)
        app.buttons["Delete viewing"].firstMatch.tap()
        app.sheets.buttons["Delete viewing"].firstMatch.tap()
        XCTAssertTrue(history.element(boundBy: 1).waitForNonExistence(timeout: 5))
        history.firstMatch.tap()
        XCTAssertTrue(app.buttons["rating-8"].isSelected)
    }

    func testSearchResultListIcons() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Dune\n")
        let first = app.buttons["movie-693134"]
        let second = app.buttons["movie-438631"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue((first.value as? String ?? "").isEmpty)

        func save(_ movie: XCUIElement, watched: Bool) {
            movie.tap()
            app.buttons[watched ? "Add to watched" : "Add to watchlist"].tap()
            app.buttons[watched ? "Save as watched" : "Save to watchlist"].tap()
            XCTAssertTrue(app.buttons[watched ? "Watch again" : "Edit watchlist note"]
                .waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(movie.waitForExistence(timeout: 5))
        }

        save(first, watched: false)
        XCTAssertEqual(first.value as? String, "Watchlist")
        XCTAssertTrue((second.value as? String ?? "").isEmpty)
        save(second, watched: true)
        XCTAssertEqual(second.value as? String, "Watched")
        capture("Watchlist and watched icons")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["export-watchlist"].isEnabled)
        XCTAssertTrue(app.buttons["export-watched"].isEnabled)
        capture("Settings and exports")
        app.tabBars.buttons["Home"].tap()
        save(first, watched: true)
        XCTAssertEqual(first.value as? String, "Watched")
        save(first, watched: false)
        XCTAssertEqual(first.value as? String, "Watchlist and Watched")
        capture("Both icons")
        checkExport("Watchlist", in: app)
    }

    func testWatchlistOrderOnHome() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Dune\n")
        let first = app.buttons["movie-693134"]
        let second = app.buttons["movie-438631"]
        for movie in [first, second] {
            XCTAssertTrue(movie.waitForExistence(timeout: 5))
            movie.tap()
            app.buttons["Add to watchlist"].tap()
            app.buttons["Save to watchlist"].tap()
            XCTAssertTrue(app.buttons["Edit watchlist note"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
        }
        app.buttons["Clear search"].tap()
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        let order = app.buttons["watchlist-order"]
        XCTAssertTrue(order.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["People"].exists)
        capture("Home with watchlist")
        XCTAssertLessThan(second.frame.minX, first.frame.minX)
        order.tap()
        app.buttons["Oldest first"].tap()
        XCTAssertLessThan(first.frame.minX, second.frame.minX)
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(order.waitForExistence(timeout: 8))
        XCTAssertLessThan(first.frame.minX, second.frame.minX)
        order.tap()
        app.buttons["Newest first"].tap()
        XCTAssertLessThan(second.frame.minX, first.frame.minX)
    }

    func testSearchCreditsAndWatchlist() throws {
        let app = try launch()
        submit("fixture", in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Dune\n")
        let result = app.buttons["movie-693134"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["movie-438631"].exists)
        result.tap()
        XCTAssertTrue(app.staticTexts["Filmmakers"].waitForExistence(timeout: 5))
        app.buttons["Add to watchlist"].firstMatch.tap()
        let save = app.buttons["Save to watchlist"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["Edit watchlist note"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Top billed cast"].exists)
        XCTAssertTrue(app.buttons["person-1115531"].exists)
        XCTAssertTrue(app.buttons["person-1190668"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Clear search"].tap()
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        XCTAssertTrue(app.buttons["watchlist-order"].waitForExistence(timeout: 5))
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("Saved"))
        result.tap()
        app.buttons["Edit watchlist note"].firstMatch.tap()
        let remove = app.buttons["Remove from watchlist"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        let confirm = app.sheets.buttons["Remove from watchlist"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["Add to watchlist"].firstMatch.waitForExistence(timeout: 3))
    }
}
