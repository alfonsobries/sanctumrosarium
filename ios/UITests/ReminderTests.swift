import XCTest

/// The notifications, as the system delivers them.
@MainActor
final class ReminderTests: XCTestCase {
  private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  override func setUp() async throws { continueAfterFailure = false }

  func testTurningItOnAsksAndTheNoticeOpensTheApp() {
    let soon = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSinceNow: 75))
    let app = XCUIApplication.open(["-demo", "today", "-rosaryReminderAt", "\(soon.hour! * 60 + soon.minute!)"])
    app.buttons["Ajustes"].tap()
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Recordatorio diario'")).firstMatch.tap()
    let toggle = app.switches.firstMatch
    XCTAssert(toggle.waitForExistence(timeout: 5))
    toggle.switches.firstMatch.tap()
    let allow = home.buttons["Permitir"]
    if allow.waitForExistence(timeout: 5) { allow.tap() }
    XCTAssert(app.datePickers.firstMatch.waitForExistence(timeout: 5))
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "reminder-on"
    picture.lifetime = .keepAlways
    add(picture)

    XCUIDevice.shared.press(.home)
    let notice = home.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS 'Es la hora del Rosario'")).firstMatch
    XCTAssert(notice.waitForExistence(timeout: 100), "The reminder never arrived")
    notice.tap()
    XCTAssert(app.wait(for: .runningForeground, timeout: 10))
    // Still there a moment later, on the day's Rosary.
    XCTAssert(app.buttons["Rezar el Rosario"].waitForExistence(timeout: 10))
  }
}
