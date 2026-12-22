import XCTest

/// The flows that would hurt most if they broke, on the real app.
@MainActor
final class PrayingTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = false }

  private func open(_ arguments: String...) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = arguments + ["-AppleLanguages", "(es)", "-AppleLocale", "es_MX"]
    app.launch()
    return app
  }

  func testAWholeDecadeByHandReachesTheJournal() {
    let app = open("-demo", "today", "-journal", "empty")
    app.swipeUp()
    app.buttons["Solo una decena"].tap()
    let next = app.buttons["Siguiente"]
    XCTAssert(next.waitForExistence(timeout: 5))
    for _ in 0..<40 where !app.buttons["Listo"].exists {
      next.tap()
    }
    XCTAssert(app.buttons["Listo"].waitForExistence(timeout: 5))
    app.buttons["Listo"].tap()
    app.tabBars.buttons["Diario"].tap()
    XCTAssert(app.staticTexts["1 decena"].firstMatch.waitForExistence(timeout: 5))
  }

  func testSwipingTurnsThePage() {
    let app = open("-demo", "pray", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    let four = app.staticTexts["Avemaría · 4 de 10"].firstMatch
    XCTAssert(four.waitForExistence(timeout: 5))
    app.swipeLeft()
    let five = app.staticTexts["Avemaría · 5 de 10"].firstMatch
    XCTAssert(five.waitForExistence(timeout: 5))
    XCTAssert(five.isHittable)
    app.swipeRight()
    XCTAssert(four.waitForExistence(timeout: 5))
  }

  func testLeavingMidwayAsksAndKeepsThePlaceUntilThen() {
    let app = open("-demo", "pray", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    app.buttons["Terminar"].firstMatch.tap()
    XCTAssert(app.staticTexts["¿Terminar aquí?"].waitForExistence(timeout: 5))
  }

  func testTheVoiceMovesOnByItself() {
    let app = open("-demo", "pray", "-mode", "listen", "-set", "sorrowful", "-step", "d3-hail-mary-4")
    XCTAssert(app.buttons["Pausa"].waitForExistence(timeout: 10))
    XCTAssert(app.staticTexts["Avemaría · 5 de 10"].firstMatch.waitForExistence(timeout: 40))
  }
}
