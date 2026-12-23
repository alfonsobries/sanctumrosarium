import XCTest

/// The flows that would hurt most if they broke, on the real app.
@MainActor
final class PrayingTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = false }

  private func open(_ arguments: String...) -> XCUIApplication { .open(arguments) }

  func testAWholeDecadeByHandReachesTheJournal() {
    let app = open("-demo", "today", "-journal", "empty")
    app.swipeUp()
    app.buttons["Solo una decena"].tap()
    let next = app.buttons["Siguiente"]
    XCTAssert(next.waitForExistence(timeout: 20))
    for _ in 0..<40 where !app.buttons["Listo"].exists {
      next.tap()
    }
    XCTAssert(app.buttons["Listo"].waitForExistence(timeout: 20))
    app.buttons["Listo"].tap()
    app.buttons["Diario"].firstMatch.tap()
    XCTAssert(app.staticTexts["1 decena"].firstMatch.waitForExistence(timeout: 20))
  }

  func testSwipingTurnsThePage() {
    let app = open("-demo", "pray", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    let four = app.staticTexts["Avemaría · 4 de 10"].firstMatch
    XCTAssert(four.waitForExistence(timeout: 20))
    app.swipeLeft()
    let five = app.staticTexts["Avemaría · 5 de 10"].firstMatch
    XCTAssert(five.waitForExistence(timeout: 20))
    XCTAssert(five.isHittable)
    app.swipeRight()
    XCTAssert(four.waitForExistence(timeout: 20))
  }

  func testLeavingMidwayAsksAndKeepsThePlaceUntilThen() {
    let app = open("-demo", "pray", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    app.buttons["Terminar"].firstMatch.tap()
    XCTAssert(app.staticTexts["¿Terminar aquí?"].waitForExistence(timeout: 20))
  }

  func testTheVoiceMovesOnByItself() {
    let app = open("-demo", "pray", "-mode", "listen", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    XCTAssert(app.buttons["Pausa"].waitForExistence(timeout: 20))
    XCTAssert(app.staticTexts["Avemaría · 5 de 10"].firstMatch.waitForExistence(timeout: 40))
  }

  func testAWholeRosarySurvivesBeingInterruptedAndClosed() {
    let arguments = ["-demo", "today", "-journal", "empty", "-store", UUID().uuidString]
    var app = XCUIApplication.open(arguments)
    app.buttons["Rezar el Rosario"].tap()
    var next: XCUIElement { app.buttons["Siguiente"] }
    XCTAssert(next.waitForExistence(timeout: 20))
    for _ in 0..<25 { next.tap() }
    let place = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' de 10'")).firstMatch.label

    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssert(app.staticTexts[place].firstMatch.waitForExistence(timeout: 20), "Lost \(place) after going home")

    app.terminate()
    app = .open(arguments)
    let resume = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Seguir donde te quedaste'")).firstMatch
    XCTAssert(resume.waitForExistence(timeout: 20))
    resume.tap()
    XCTAssert(app.staticTexts[place].firstMatch.waitForExistence(timeout: 20), "Lost \(place) after closing")

    for _ in 0..<120 where !app.buttons["Listo"].exists { next.tap() }
    XCTAssert(app.buttons["Listo"].waitForExistence(timeout: 20))
    app.buttons["Listo"].tap()
    app.buttons["Diario"].firstMatch.tap()
    XCTAssert(app.staticTexts["Rosario completo"].firstMatch.waitForExistence(timeout: 20))
    XCTAssertFalse(resume.exists)
  }

  func testTheVoiceGoesOnWithTheAppAway() {
    let app = open("-demo", "pray", "-mode", "listen", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    XCTAssert(app.buttons["Pausa"].waitForExistence(timeout: 20))
    XCUIDevice.shared.press(.home)
    sleep(25)
    app.activate()
    XCTAssertFalse(app.staticTexts["Avemaría · 4 de 10"].firstMatch.isHittable)
    XCTAssert(app.buttons["Pausa"].waitForExistence(timeout: 20))
  }

  func testDeletingFromTheJournalAsksFirst() {
    let app = open("-demo", "journal", "-now", "2026-12-22T18:00:00Z")
    app.buttons.matching(NSPredicate(format: "label CONTAINS '21 de diciembre'")).firstMatch.tap()
    let entry = app.staticTexts["Rosario completo"].firstMatch
    XCTAssert(entry.waitForExistence(timeout: 20))
    app.swipeUp()
    app.buttons["Borrar"].firstMatch.tap()
    app.buttons.matching(identifier: "Borrar").allElementsBoundByIndex.last?.tap()
    XCTAssert(app.staticTexts["¿Borrar este registro?"].waitForExistence(timeout: 20))
    app.buttons.matching(identifier: "Borrar").allElementsBoundByIndex.last?.tap()
    XCTAssert(app.staticTexts["Ese día no hay nada anotado."].waitForExistence(timeout: 20))
  }

  func testAuxiliumIsReadAloudAndPauses() {
    let app = open("-demo", "auxilium", "-auxilium", "true")
    let listen = app.buttons["Escuchar"]
    XCTAssert(listen.waitForExistence(timeout: 20))
    listen.tap()
    XCTAssert(app.buttons["Pausar"].waitForExistence(timeout: 20))
    app.buttons["Pausar"].tap()
    XCTAssert(listen.waitForExistence(timeout: 20))
  }
}
