import XCTest

/// The notifications, as the system delivers them.
@MainActor
final class ReminderTests: XCTestCase {
  private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  override func setUp() async throws { continueAfterFailure = false }

  func testTurningItOnAsksAndTheNoticeOpensTheApp() {
    // Far enough for a slow machine to turn it on before its time.
    let soon = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSinceNow: 270))
    let app = XCUIApplication.open(["-demo", "today", "-rosaryReminderAt", "\(soon.hour! * 60 + soon.minute!)"])
    app.buttons["Ajustes"].tap()
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Recordatorio diario'")).firstMatch.tap()
    let toggle = app.switches.firstMatch
    XCTAssert(toggle.waitForExistence(timeout: 20))
    toggle.switches.firstMatch.tap()
    // The alert is in the simulator's language, not the app's.
    let allow = home.buttons.matching(NSPredicate(format: "label IN {'Permitir', 'Allow'}")).firstMatch
    // A new simulator can take more than a minute to ask.
    if allow.waitForExistence(timeout: 100) { allow.tap() }
    XCTAssert(app.datePickers.firstMatch.waitForExistence(timeout: 20))
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "reminder-on"
    picture.lifetime = .keepAlways
    add(picture)

    // Another app in front: on some devices the home button leaves this one active.
    XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
    let notice = home.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS 'Es la hora del Rosario'")).firstMatch
    let asked = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    asked.name = "reminder-waiting"
    asked.lifetime = .keepAlways
    add(asked)
    XCTAssert(notice.waitForExistence(timeout: 330), "The reminder never arrived")
    notice.tap()
    XCTAssert(app.wait(for: .runningForeground, timeout: 10))
    // Still there a moment later, on the day's Rosary.
    XCTAssert(app.buttons["Rezar el Rosario"].waitForExistence(timeout: 20))
  }
}
