// Throwaway probe, never merged. Prints one PROBE block per variant; a variant that takes the
// app down reports `crash` and the test still goes on to the next one.

#if os(iOS)
import XCTest

final class UndoProbeTests: XCTestCase {
    @MainActor func testConformOnly() { probe("ConformOnly") }
    @MainActor func testAppleForm() { probe("AppleForm") }
    @MainActor func testMainActor() { probe("MainActor") }
    @MainActor func testUndoMethod() { probe("UndoMethod") }
    @MainActor func testCloseAfter() { probe("CloseAfter") }
    @MainActor func testWindowManager() { probe("WindowManager") }
    @MainActor func testPlainButton() { probe("PlainButton") }

    /// Runs the variant twice, then undoes twice.
    @MainActor
    private func probe(_ variant: String) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-undo-probe", "-uitest-ephemeral-store", "-reviewPromptDisabled"]
        app.launch()

        for run in 1...2 {
            app.buttons[variant].tap()
            let finished = app.staticTexts.matching(
                NSPredicate(format: "identifier == 'probeStatus' AND label BEGINSWITH %@", "finished=\(run) ")
            ).firstMatch
            XCTAssertTrue(finished.waitForExistence(timeout: 10), "\(variant) run \(run) should finish")
        }
        // Leaves the system time to close its groups by itself.
        _ = app.staticTexts["never"].waitForExistence(timeout: 3)
        print("PROBE \(variant) TRACE\n\(app.staticTexts["probeTrace"].label)")

        for attempt in 1...2 {
            app.typeKey("z", modifierFlags: .command)
            _ = app.staticTexts["never"].waitForExistence(timeout: 2)
            guard app.state == .runningForeground else {
                print("PROBE \(variant) RESULT undo#\(attempt) crash")
                return
            }
            print("PROBE \(variant) RESULT undo#\(attempt) \(app.staticTexts["probeStatus"].label)")
        }
    }
}
#endif
