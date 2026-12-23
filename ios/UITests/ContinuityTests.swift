import XCTest

/// What happens around the prayer: another devotion, a link, midnight.
@MainActor
final class ContinuityTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = false }

  private func follow(_ link: String) {
    XCUIDevice.shared.system.open(URL(string: "sanctamaria://\(link)")!)
    let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    if home.buttons["Abrir"].waitForExistence(timeout: 2) { home.buttons["Abrir"].tap() }
  }

  func testANewRosaryLeavesTheOldRecordAlone() {
    let app = XCUIApplication.open(["-demo", "resume", "-step", "d3-hail-mary-4", "-journal", "empty"])
    app.buttons["Rezar el Rosario"].tap()
    XCTAssert(app.buttons["Siguiente"].waitForExistence(timeout: 5))
    app.buttons["Terminar"].firstMatch.tap()
    app.buttons["Diario"].firstMatch.tap()
    XCTAssert(app.staticTexts["Ese día no hay nada anotado."].firstMatch.waitForExistence(timeout: 5))
  }

  func testTheRosaryTakesTheVoiceFromAuxilium() {
    let app = XCUIApplication.open(["-demo", "auxilium", "-auxilium", "true", "-mode", "listen"])
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 5))
    app.buttons["Escuchar"].tap()
    XCTAssert(app.buttons["Pausar"].waitForExistence(timeout: 10))
    follow("pray")
    XCTAssert(app.buttons["Pausa"].waitForExistence(timeout: 10))
    XCTAssert(app.staticTexts["Credo de los Apóstoles"].firstMatch.waitForExistence(timeout: 30), "The voice did not move on")
  }

  func testTheAuxiliumLinkShowsItFromAnyTab() {
    let app = XCUIApplication.open(["-demo", "journal", "-auxilium", "true"])
    follow("auxilium")
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 10))
  }

  func testAskingToPrayClosesTheSettings() {
    let app = XCUIApplication.open(["-demo", "today"])
    app.buttons["Ajustes"].tap()
    XCTAssert(app.staticTexts["Recordatorio diario"].firstMatch.waitForExistence(timeout: 5))
    follow("pray")
    XCTAssert(app.buttons["Siguiente"].waitForExistence(timeout: 10))
    XCTAssert(app.buttons["Siguiente"].isHittable)
  }

  func testComingBackAfterMidnightShowsTheNewDay() {
    // 23:59:45 of a Tuesday, wherever this runs.
    var parts = DateComponents(year: 2026, month: 12, day: 22, hour: 23, minute: 59, second: 45)
    parts.calendar = .current
    let app = XCUIApplication.open(["-demo", "today", "-now", parts.date!.formatted(.iso8601)])
    XCTAssert(app.staticTexts["Misterios dolorosos"].firstMatch.waitForExistence(timeout: 5))
    // Another app in front: on some devices the home button leaves this one active.
    XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
    sleep(16)
    app.activate()
    XCTAssert(app.staticTexts["Misterios gloriosos"].firstMatch.waitForExistence(timeout: 5))
  }

  func testTheMonthShowsEveryDay() {
    let app = XCUIApplication.open(["-demo", "journal", "-now", "2026-10-22T18:00:00Z"])
    for day in ["jueves 1", "viernes 2", "sábado 3", "domingo 4", "sábado 31"] {
      let words = day.split(separator: " ")
      let label = NSPredicate(format: "label BEGINSWITH[c] %@ AND label CONTAINS %@", String(words[0]), " \(words[1]) de")
      XCTAssert(app.buttons.matching(label).firstMatch.waitForExistence(timeout: 3), day)
    }
  }
}
