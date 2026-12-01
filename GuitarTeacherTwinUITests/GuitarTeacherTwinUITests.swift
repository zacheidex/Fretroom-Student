import XCTest

@MainActor
final class GuitarTeacherTwinUITests: XCTestCase {
    private func application() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FretroomTestLibrary", UUID().uuidString]
        return app
    }
    override func setUpWithError() throws {
        continueAfterFailure = false
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
    }

    func testLanguageSwitchPersistsAcrossRelaunchAndLocalizesLessons() throws {
        let app = application()
        app.launchArguments += ["-AppleLanguages", "(ko)"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Practice room"].waitForExistence(timeout: 5))
        app.buttons["settings"].tap()
        app.buttons["language-zh-Hans"].tap()
        XCTAssertTrue(app.staticTexts["应用语言"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["startLesson"].tap()
        XCTAssertTrue(app.staticTexts["空弦热身"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["startListening"].label, "开始听我弹")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["练习室"].waitForExistence(timeout: 5))
        app.buttons["settings"].tap()
        app.buttons["language-ko"].tap()
        XCTAssertTrue(app.staticTexts["앱 언어"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["startLesson"].tap()
        XCTAssertTrue(app.staticTexts["개방현 워밍업"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["startListening"].label, "연주 시작")
        app.buttons["closeSheet"].tap()
        app.buttons["settings"].tap()
        app.buttons["language-en"].tap()
        app.buttons["closeSheet"].tap()
        XCTAssertTrue(app.staticTexts["Practice room"].exists)
    }

    #if targetEnvironment(simulator)
    func testDeniedMicrophoneShowsRecoveryAndLeavesExamplesAvailable() throws {
        let app = application()
        app.resetAuthorizationStatus(for: .microphone)
        defer { app.resetAuthorizationStatus(for: .microphone) }
        app.launch()
        app.buttons["startLesson"].tap()
        let listen = app.buttons["startListening"]
        XCTAssertTrue(listen.waitForExistence(timeout: 4))
        if !listen.isHittable { app.swipeUp() }
        listen.tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let names = ["Don’t Allow", "Don't Allow", "不允许", "허용 안 함", "허용하지 않음"]
        let deny = system.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 8))
        deny.tap()
        XCTAssertTrue(app.buttons["Open Settings"].waitForExistence(timeout: 4))
        app.buttons["playExample"].tap()
        XCTAssertEqual(app.buttons["playExample"].label, "Stop example")
    }
    #endif

    func testRecordedSampleProducesFeedbackAndDoesNotChangeTheJournal() throws {
        let app = application()
        app.launch()
        app.buttons["startLesson"].tap()
        let sample = app.buttons["sampleTake"]
        if !sample.isHittable { app.swipeUp() }
        sample.tap()
        XCTAssertTrue(app.staticTexts["83%"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["80%"].exists)
        XCTAssertTrue(app.staticTexts["Heard D♯3"].exists)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Sample recording review"
        capture.lifetime = .keepAlways
        add(capture)
        app.buttons["Try it yourself"].tap()
        XCTAssertTrue(app.buttons["startListening"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["tab-progress"].tap()
        XCTAssertTrue(app.staticTexts["Your first take goes here."].exists)
    }

    func testExamplesToolsAndLibrary() throws {
        let app = application()
        app.launch()
        app.buttons["startLesson"].tap()
        app.buttons["playExample"].tap()
        XCTAssertEqual(app.buttons["playExample"].label, "Stop example")
        app.buttons["playExample"].tap()
        XCTAssertEqual(app.buttons["playExample"].label, "Hear example")
        app.buttons["closeSheet"].tap()

        let tuner = app.buttons["tuner"]
        if !tuner.isHittable { app.swipeUp() }
        tuner.tap()
        app.buttons["A2"].tap()
        XCTAssertTrue(app.buttons["Hear A2 reference"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["metronome"].tap()
        app.buttons["toggleMetronome"].tap()
        XCTAssertEqual(app.buttons["toggleMetronome"].label, "Stop")
        app.buttons["toggleMetronome"].tap()
        app.buttons["closeSheet"].tap()

        app.buttons["tab-lessons"].tap()
        app.buttons["Scales"].tap()
        app.buttons["lesson-c-major"].tap()
        XCTAssertTrue(app.staticTexts["C major ascent"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["My phrases"].tap()
        app.buttons["capturePhrase"].tap()
        XCTAssertTrue(app.buttons["Start capture"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["tab-progress"].tap()
        XCTAssertTrue(app.staticTexts["Practice journal"].exists)
    }

    func testAssignedRhythmTeacherGivesDifferentAdviceAndLoopsTheMistake() throws {
        let app = application()
        app.launch()
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "Studio home portrait"; home.lifetime = .keepAlways; add(home)
        app.buttons["tab-teachers"].tap()
        let maya = app.buttons["assign-maya"]
        XCTAssertTrue(maya.waitForExistence(timeout: 4))
        let photo = XCTAttachment(screenshot: app.screenshot())
        photo.name = "Teacher faculty"; photo.lifetime = .keepAlways; add(photo)
        maya.tap()
        XCTAssertTrue(maya.isSelected, app.debugDescription)
        app.buttons["tab-studio"].tap()
        XCTAssertTrue(app.staticTexts["Maya Reyes"].waitForExistence(timeout: 4), app.debugDescription)
        app.buttons["startLesson"].tap()
        let sample = app.buttons["sampleTake"]
        if !sample.isHittable { app.swipeUp() }
        sample.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Count the beat before it")).firstMatch.waitForExistence(timeout: 6))
        app.buttons["targetedDrill"].tap()
        XCTAssertTrue(app.buttons["Return to full lesson"].exists)
        XCTAssertEqual(app.buttons["playExample"].label, "Loop example")
        app.buttons["playExample"].tap()
        XCTAssertEqual(app.buttons["playExample"].label, "Stop example")
        app.buttons["Return to full lesson"].tap()
        XCTAssertEqual(app.buttons["playExample"].label, "Hear example")
    }

    func testChordShapesAndCourseLibrary() throws {
        let app = application()
        app.launch()
        let chords = app.buttons["chords"]
        if !chords.isHittable { app.swipeUp() }
        chords.tap()
        app.buttons["Am"].tap()
        let hear = app.buttons["Hear Am"]
        XCTAssertTrue(hear.waitForExistence(timeout: 4))
        hear.tap()
        XCTAssertTrue(app.buttons["Stop example"].exists)
        app.buttons["closeSheet"].tap()
        app.buttons["tab-lessons"].tap()
        app.buttons["Courses"].tap()
        app.buttons["course-in-the-pocket"].tap()
        XCTAssertTrue(app.buttons["shareCourse"].exists)
        app.buttons["Continue this course"].tap()
        XCTAssertTrue(app.staticTexts["Alternating bass"].waitForExistence(timeout: 3))
    }

    func testTeacherCreatesTwinAndAssignsItToANewCourse() throws {
        let app = application()
        app.launch()
        app.buttons["tab-teachers"].tap()
        app.buttons["createTwin"].tap()
        let name = app.textFields["twinName"]
        name.tap(); name.typeText("Sam\n")
        app.buttons["Rhythm & groove"].tap()
        let saveTeacher = app.buttons["Save teacher"]
        for _ in 0..<4 where !saveTeacher.isHittable { app.swipeUp() }
        saveTeacher.tap()
        app.buttons["tab-lessons"].tap()
        app.buttons["Courses"].tap()
        app.buttons["buildCourse"].tap()
        let title = app.textFields["courseName"]
        title.tap(); title.typeText("Friday guitar\n")
        app.buttons["coursePick-open"].tap()
        let saveCourse = app.buttons["Save course"]
        for _ in 0..<5 where !saveCourse.isHittable { app.swipeUp() }
        saveCourse.tap()
        app.buttons["tab-teachers"].tap()
        let sam = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Sam,'")).firstMatch
        for _ in 0..<4 where !sam.isHittable { app.swipeUp() }
        sam.tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["Sam"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["currentCourseMenu"].label.contains("Friday guitar"))
        app.buttons["startLesson"].tap()
        XCTAssertTrue(app.staticTexts["Open-string warm-up"].exists)
    }

    #if os(iOS)
    func testWorkspaceRecordsADemonstrationAndOpensItAsAListeningAssignment() throws {
        let app = application()
        app.launch()
        let workspace = app.segmentedControls["workspace"]
        workspace.buttons["Teacher"].tap()
        XCTAssertTrue(app.staticTexts["Teacher desk"].waitForExistence(timeout: 4))
        let desk = XCTAttachment(screenshot: app.screenshot())
        desk.name = "Teacher desk"; desk.lifetime = .keepAlways; add(desk)
        app.buttons["deskCapture"].tap()
        XCTAssertTrue(app.buttons["Start capture"].exists)
        XCTAssertTrue(app.buttons["Use an audio file"].exists)
        app.buttons["editSample"].tap()
        XCTAssertTrue(app.staticTexts["Review your demonstration"].waitForExistence(timeout: 8))
        app.buttons["scoreNote-0"].tap()
        app.buttons["demoPitch-Increment"].tap()
        XCTAssertTrue(app.buttons["Restore detected pitch"].exists)
        let attach = app.switches["includeOriginal"].firstMatch
        for _ in 0..<3 where !attach.isHittable { app.swipeUp() }
        XCTAssertEqual(attach.value as? String, "0")
        attach.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        XCTAssertEqual(attach.value as? String, "1")
        let save = app.buttons["Save to lessons"]
        for _ in 0..<4 where !save.isHittable { app.swipeUp() }
        save.tap()
        let place = app.buttons["Use in a new course"]
        XCTAssertTrue(place.waitForExistence(timeout: 5), app.debugDescription)
        place.tap()
        let title = app.textFields["courseName"]
        title.tap(); title.typeText("Listening lab\n")
        app.buttons["courseTeacherPicker"].tap()
        app.buttons["Sora Han"].tap()
        app.buttons["Listen & echo"].tap()
        app.buttons["Save course"].tap()
        XCTAssertTrue(app.buttons["deskCapture"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["Teacher desk"].waitForExistence(timeout: 5))
        app.buttons["tab-progress"].tap()
        XCTAssertTrue(app.buttons["Import a student review"].exists)
        app.buttons["tab-studio"].tap()
        workspace.buttons["Student"].tap()
        app.buttons["startLesson"].tap()
        let hint = app.buttons["noteHint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 4))
        XCTAssertEqual(hint.label, "Reveal notes")
        let room = XCTAttachment(screenshot: app.screenshot())
        room.name = "Listening assignment"; room.lifetime = .keepAlways; add(room)
        hint.tap()
        XCTAssertEqual(hint.label, "Hide notes")
        XCTAssertTrue(app.buttons["scoreNote-0"].label.contains("F2"))
        let original = app.buttons["playOriginal"]
        for _ in 0..<3 where !original.isHittable { app.swipeUp() }
        original.tap()
        XCTAssertEqual(original.label, "Stop recording")
        original.tap()
    }
    #endif
}
