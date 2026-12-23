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

  /// Once the screen has finished sliding in: before that, the tap lands nowhere.
  private func goBack(in app: XCUIApplication) {
    let back = app.buttons["BackButton"].firstMatch
    XCTAssert(back.wait(for: \.isHittable, toEqual: true, timeout: 20))
    sleep(1)
    back.tap()
  }

  func testANewRosaryLeavesTheOldRecordAlone() {
    let app = XCUIApplication.open(["-demo", "resume", "-step", "d3-hail-mary-4", "-journal", "empty"])
    app.buttons["Rezar el Rosario"].tap()
    XCTAssert(app.buttons["Siguiente"].waitForExistence(timeout: 20))
    app.buttons["Terminar"].firstMatch.tap()
    app.buttons["Diario"].firstMatch.tap()
    XCTAssert(app.staticTexts["Ese día no hay nada anotado."].firstMatch.waitForExistence(timeout: 20))
  }

  func testTheRosaryTakesTheVoiceFromAuxilium() {
    let app = XCUIApplication.open(["-demo", "auxilium", "-auxilium", "true", "-mode", "listen"])
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 20))
    app.buttons["Escuchar"].tap()
    XCTAssert(app.buttons["Pausar"].waitForExistence(timeout: 20))
    follow("pray")
    XCTAssert(app.buttons["Pausa"].waitForExistence(timeout: 20))
    XCTAssert(app.staticTexts["Credo de los Apóstoles"].firstMatch.waitForExistence(timeout: 30), "The voice did not move on")
  }

  func testTheAuxiliumLinkShowsItFromAnyTab() {
    let app = XCUIApplication.open(["-demo", "journal", "-auxilium", "true"])
    follow("auxilium")
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 20))
  }

  func testTheAuxiliumLinkSetsTheRosaryAside() {
    let app = XCUIApplication.open(["-demo", "pray", "-step", "d2-hail-mary-4", "-auxilium", "true"])
    XCTAssert(app.buttons["Siguiente"].waitForExistence(timeout: 20))
    follow("auxilium")
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 20))
    XCTAssert(app.buttons["Escuchar"].isHittable)
    follow("pray")
    XCTAssert(app.staticTexts["Avemaría · 4 de 10"].firstMatch.waitForExistence(timeout: 20))
  }

  /// With the prayer left open here, the watch goes on with it.
  private func prayOnTheWatch(_ decades: String, from step: String = "d2-announce") -> XCUIApplication {
    XCUIApplication.open(["-demo", "pray", "-set", "joyful", "-step", step, "-journal", "empty", "-watch", decades])
  }

  func testAMessageFromTheWatchDoesNotMoveWhoIsPraying() {
    let app = prayOnTheWatch("1,2,4", from: "d3-hail-mary-8")
    let place = app.staticTexts["Avemaría · 8 de 10"].firstMatch
    XCTAssert(place.waitForExistence(timeout: 20))
    sleep(3)
    XCTAssert(place.exists)
    app.buttons["Siguiente"].tap()
    XCTAssert(app.staticTexts["Avemaría · 9 de 10"].firstMatch.waitForExistence(timeout: 20))
  }

  func testAFinishedRosaryIsNotOfferedAgain() {
    let app = XCUIApplication.open(["-demo", "pray", "-decade", "1", "-step", "d1-glory-be", "-auxilium", "true"])
    while app.buttons["Siguiente"].firstMatch.exists { app.buttons["Siguiente"].firstMatch.tap() }
    XCTAssert(app.buttons["Listo"].waitForExistence(timeout: 20))
    follow("auxilium")
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 20))
    goBack(in: app)
    XCTAssert(app.buttons["Rezar el Rosario"].waitForExistence(timeout: 20))
    XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seguir donde te quedaste'")).firstMatch.exists)
  }

  func testARosaryDeletedHalfwayIsNotOfferedAgain() {
    let app = XCUIApplication.open(["-demo", "pray", "-step", "d2-glory-be", "-auxilium", "true", "-journal", "empty"])
    for _ in 0..<2 { app.buttons["Siguiente"].tap() }
    follow("auxilium")
    XCTAssert(app.buttons["Escuchar"].waitForExistence(timeout: 20))
    goBack(in: app)
    let goOn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seguir donde te quedaste'")).firstMatch
    XCTAssert(goOn.waitForExistence(timeout: 20))
    app.buttons["Diario"].firstMatch.tap()
    let remove = app.buttons.matching(identifier: "Borrar")
    XCTAssert(remove.firstMatch.waitForExistence(timeout: 20))
    // The entry's menu, and then its only choice.
    remove.firstMatch.tap()
    sleep(1)
    remove.allElementsBoundByIndex.last?.tap()
    XCTAssert(app.staticTexts["¿Borrar este registro?"].waitForExistence(timeout: 20))
    remove.allElementsBoundByIndex.last?.tap()
    XCTAssert(app.staticTexts["Ese día no hay nada anotado."].firstMatch.waitForExistence(timeout: 20))
    app.buttons["Rezar"].firstMatch.tap()
    XCTAssert(app.buttons["Rezar el Rosario"].waitForExistence(timeout: 20))
    XCTAssertFalse(goOn.exists)
  }

  func testARosaryFinishedOnTheWatchIsNotUndoneHere() {
    let app = prayOnTheWatch("1,2,3,4,5")
    XCTAssert(app.buttons["Listo"].waitForExistence(timeout: 20))
    app.buttons["Listo"].tap()
    app.buttons["Diario"].firstMatch.tap()
    XCTAssert(app.staticTexts["1 rosario"].firstMatch.waitForExistence(timeout: 20))
    XCTAssert(app.staticTexts["5 decenas"].firstMatch.exists)
  }

  func testTheRosaryGoesOnFromWhereTheWatchLeftIt() {
    let app = prayOnTheWatch("1,2,3")
    let title = NSPredicate(format: "label CONTAINS[c] %@", "Presentación")
    XCTAssert(app.descendants(matching: .any).matching(title).firstMatch.waitForExistence(timeout: 20))
    app.buttons["Terminar"].firstMatch.tap()
    XCTAssert(app.staticTexts["¿Terminar aquí?"].waitForExistence(timeout: 20))
    let leave = app.buttons.matching(identifier: "Terminar")
    leave.element(boundBy: leave.count - 1).tap()
    XCTAssert(app.staticTexts["¿Terminar aquí?"].waitForNonExistence(timeout: 20))
    XCTAssert(app.buttons["Rezar el Rosario"].wait(for: \.isHittable, toEqual: true, timeout: 20))
    app.buttons["Diario"].firstMatch.tap()
    XCTAssert(app.staticTexts["3 decenas"].firstMatch.waitForExistence(timeout: 20))
  }

  func testAskingToPrayClosesTheSettings() {
    let app = XCUIApplication.open(["-demo", "today"])
    app.buttons["Ajustes"].tap()
    XCTAssert(app.staticTexts["Recordatorio diario"].firstMatch.waitForExistence(timeout: 20))
    follow("pray")
    XCTAssert(app.buttons["Siguiente"].waitForExistence(timeout: 20))
    XCTAssert(app.buttons["Siguiente"].isHittable)
  }

  func testComingBackAfterMidnightShowsTheNewDay() {
    // 23:59:45 of a Tuesday, wherever this runs.
    var parts = DateComponents(year: 2026, month: 12, day: 22, hour: 23, minute: 59, second: 45)
    parts.calendar = .current
    let app = XCUIApplication.open(["-demo", "today", "-now", parts.date!.formatted(.iso8601)])
    XCTAssert(app.staticTexts["Misterios dolorosos"].firstMatch.waitForExistence(timeout: 20))
    // Another app in front: on some devices the home button leaves this one active.
    XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
    sleep(16)
    app.activate()
    XCTAssert(app.staticTexts["Misterios gloriosos"].firstMatch.waitForExistence(timeout: 20))
  }

  func testTheMonthShowsEveryDay() {
    let app = XCUIApplication.open(["-demo", "journal", "-now", "2026-10-22T18:00:00Z"])
    for day in ["jueves 1", "viernes 2", "sábado 3", "domingo 4", "sábado 31"] {
      let words = day.split(separator: " ")
      let label = NSPredicate(format: "label BEGINSWITH[c] %@ AND label CONTAINS %@", String(words[0]), " \(words[1]) de")
      XCTAssert(app.buttons.matching(label).firstMatch.waitForExistence(timeout: 20), day)
    }
  }
}
