import XCTest

final class CourtyardUITests: XCTestCase {
    @MainActor private func keepScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testEditFixtureChangeAndReopen() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.buttons["Capture scene"].tap()
        let scroll = app.scrollViews.firstMatch
        scroll.swipeUp()

        let caption = app.staticTexts["Fixture change"]
        XCTAssertTrue(caption.isHittable)
        // Tap inside the top padding of the visible input panel.
        let panel = caption.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1))
            .withOffset(CGVector(dx: 0, dy: 9))
        panel.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Amber shield")
        app.buttons["Save & close"].tap()

        app.terminate()
        app.launch()
        app.buttons["Saved projects"].tap()
        app.buttons.containing(.staticText, identifier: "Sample courtyard").firstMatch.tap()
        app.scrollViews.firstMatch.swipeUp()
        let saved = app.descendants(matching: .any).matching(identifier: "Fixture change")
            .matching(NSPredicate(format: "value CONTAINS %@", "Amber shield")).firstMatch
        XCTAssertTrue(saved.exists, "The reopened fixture change should contain the typed text.")
        #else
        throw XCTSkip("This test edits a bundled simulator study.")
        #endif
    }

    @MainActor func testSampleToBoardProposalAndReopen() throws {
        #if targetEnvironment(simulator)
        let app = XCUIApplication()
        app.launch()
        let light = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Light '"))
        XCTAssertTrue(light.firstMatch.waitForExistence(timeout: 12))
        // Select the two lanterns by position, as a field operator would.
        let scene = light.allElementsBoundByIndex
        let left = try XCTUnwrap(scene.min { abs($0.frame.midX/app.frame.width-0.23) < abs($1.frame.midX/app.frame.width-0.23) })
        let right = try XCTUnwrap(scene.min { abs($0.frame.midX/app.frame.width-0.81) < abs($1.frame.midX/app.frame.width-0.81) })
        left.tap(); right.tap()
        XCTAssertTrue(app.staticTexts["A appears warmer than B."].exists)
        keepScreenshot("Two-source courtyard scan", app)
        app.buttons["Capture scene"].tap()
        XCTAssertTrue(app.staticTexts["Proposed · simulation"].waitForExistence(timeout: 8))
        app.buttons["Use source B"].tap()
        let divider = app.descendants(matching: .any)["Comparison divider"].firstMatch
        let handle = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handle.press(forDuration: 0.15, thenDragTo: handle.withOffset(CGVector(dx: 70, dy: 0)))
        app.sliders["Warmth"].adjust(toNormalizedSliderPosition: 0.86)
        keepScreenshot("Proposed simulation", app)
        app.buttons["Export proposal PDF"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 5) ||
                      app.buttons["Close"].exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'One-post trial'")).firstMatch.exists)
        if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        else { app.swipeDown() }
        app.buttons["Save & close"].tap()
        app.terminate(); app.launch()
        app.buttons["Saved projects"].tap()
        app.buttons.containing(.staticText, identifier: "Sample courtyard").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Proposed · simulation"].waitForExistence(timeout: 5))
        app.buttons["Field notes"].tap()
        XCTAssertTrue(app.staticTexts["A appears warmer than B."].exists)
        app.buttons["Return visit"].tap()
        XCTAssertFalse(app.buttons["Align return photograph"].exists)
        XCTAssertFalse(app.staticTexts["Installed · photograph"].exists)
        #else
        throw XCTSkip("The automated walkthrough uses the simulator's synthetic entry point.")
        #endif
    }
}
