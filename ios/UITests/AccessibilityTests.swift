import XCTest

/// The system's own audit of every screen: touch targets, labels and traits.
@MainActor
final class AccessibilityTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  /// Contrast is checked on the exact colours of every style (`skins.test.ts`): here the audit
  /// also reads text halfway under a bar and the glass of the buttons. It does not know text
  /// that scales with `@ScaledMetric` either, which has its own test below.
  private func audit(_ app: XCUIApplication, _ name: String) {
    do {
      try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) {
        // The system's own back button, and a progress bar that is only read.
        $0.element == nil || $0.element?.identifier == "progress"
      }
    } catch {
      XCTFail("\(name): \(error)")
    }
  }

  private static let screens: [(String, [String])] = [
    ("welcome", ["welcome"]), ("today", ["today", "-auxilium", "true"]), ("learn", ["learn"]), ("journal", ["journal"]),
    ("lesson", ["lesson"]), ("auxilium", ["auxilium", "-auxilium", "true"]),
    ("pray", ["pray", "-set", "joyful", "-step", "d1-hail-mary-2"]),
    ("announce", ["pray", "-set", "joyful", "-step", "d1-announce"]),
    ("reading", ["pray", "-set", "joyful", "-step", "d1-reading", "-guided", "true"]),
  ]

  private func walk(_ appearance: String) {
    for (name, screen) in Self.screens {
      audit(.open(["-demo"] + screen + ["-appearance", appearance]), "\(appearance)-\(name)")
    }
  }

  func testLight() { walk("light") }
  func testDark() { walk("dark") }

  /// The row once the screen it is on has settled.
  private func tapRow(_ label: String, in app: XCUIApplication) {
    let rows = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label))
    let deadline = Date(timeIntervalSinceNow: 20)
    repeat {
      if let row = rows.allElementsBoundByIndex.last(where: { $0.isHittable }) {
        return row.tap()
      }
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
    } while Date() < deadline
    XCTFail("\(label) never showed")
  }

  /// Halfway through a transition there are two bars, and neither has its button yet.
  private func goBack(in app: XCUIApplication) {
    let back = app.navigationBars.buttons.element(boundBy: 0)
    XCTAssert(back.wait(for: \.isHittable, toEqual: true, timeout: 20))
    back.tap()
  }

  func testDeeperScreens() {
    var app = XCUIApplication.open(["-demo", "today", "-auxilium", "true"])
    app.buttons["Ajustes"].tap()
    audit(app, "settings")
    for row in ["Voz y ritmo", "Oraciones del Rosario", "Recordatorio diario", "Auxilium Christianorum", "Estilo"] {
      tapRow(row, in: app)
      audit(app, "settings-\(row)")
      goBack(in: app)
    }
    app = .open(["-demo", "learn"])
    for row in ["Las promesas del Rosario", "La Anunciación"] {
      tapRow(row, in: app)
      audit(app, row)
      goBack(in: app)
    }
    app.swipeUp()
    app.swipeUp()
    app.swipeUp()
    let prayer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Credo'")).allElementsBoundByIndex
      .last { $0.isHittable }
    XCTAssertNotNil(prayer)
    prayer?.tap()
    audit(app, "prayer")
    app = .open(["-demo", "today"])
    app.swipeUp()
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gloriosos'")).firstMatch.tap()
    audit(app, "begin")
    app = .open(["-demo", "pray", "-decade", "1", "-step", "d1-glory-be"])
    while app.buttons["Siguiente"].firstMatch.exists { app.buttons["Siguiente"].firstMatch.tap() }
    audit(app, "finished")
  }

  func testTextGrowsWithTheSystem() {
    let height = { (size: String) in
      let app = XCUIApplication.open([
        "-demo", "pray", "-set", "joyful", "-step", "d1-hail-mary-2", "-UIPreferredContentSizeCategoryName", size,
      ])
      let line = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dios te salve'")).firstMatch
      XCTAssert(line.waitForExistence(timeout: 20))
      return line.frame.height
    }
    XCTAssertGreaterThan(height("UICTContentSizeCategoryAccessibilityXXXL"), height("UICTContentSizeCategoryL") * 2)
  }
}
