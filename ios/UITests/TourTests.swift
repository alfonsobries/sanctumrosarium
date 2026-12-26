import XCTest

/// Walks every screen and keeps a picture of each, to look at them all after a change.
/// It fails when one cannot be reached.
@MainActor
final class TourTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  private func open(_ arguments: [String], language: String = "es") -> XCUIApplication {
    .open(arguments, language: language)
  }

  private func picture(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func tap(_ app: XCUIApplication, _ label: String) {
    let element = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label))
    let target = element.allElementsBoundByIndex.last { $0.isHittable } ?? element.firstMatch
    if !target.isHittable {
      app.swipeUp()
    }
    XCTAssert(target.waitForExistence(timeout: 20), "No \(label)")
    target.tap()
  }

  private func back(_ app: XCUIApplication) {
    let named = app.buttons.matching(NSPredicate(format: "identifier == 'BackButton'")).firstMatch
    (named.exists ? named : app.navigationBars.buttons.element(boundBy: 0)).tap()
  }

  func testSettings() {
    let app = open(["-demo", "today", "-auxilium", "true"])
    app.buttons["Ajustes"].tap()
    picture("settings")
    for (row, name) in [
      ("Voz y ritmo", "voice"), ("Oraciones del Rosario", "rosary"), ("Recordatorio diario", "reminder"),
      ("Auxilium Christianorum", "auxilium"), ("Estilo", "appearance"),
    ] {
      tap(app, row)
      picture("settings-\(name)")
      back(app)
    }
  }

  func testLearning() {
    let app = open(["-demo", "learn"])
    tap(app, "Las promesas del Rosario")
    picture("promises")
    back(app)
    tap(app, "La Anunciación")
    picture("mystery")
    back(app)
    app.swipeUp()
    app.swipeUp()
    app.swipeUp()
    tap(app, "Credo")
    picture("prayer")
  }

  func testChoosingAndReading() {
    var app = open(["-demo", "today"])
    picture("today")
    app.swipeUp()
    picture("today-end")
    tap(app, "Gloriosos")
    picture("begin")
    app = open(["-demo", "pray", "-set", "joyful", "-step", "d1-reading", "-guided", "true"])
    picture("reading")
    app.buttons["Ir a"].tap()
    picture("go-to")
  }

  func testTheLargestText() {
    let huge = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    for (name, screen) in [
      ("welcome", ["welcome"]), ("today", ["today"]), ("journal", ["journal"]), ("learn", ["learn"]),
      ("pray", ["pray", "-set", "joyful", "-step", "d1-hail-mary-2"]),
      ("announce", ["pray", "-set", "joyful", "-step", "d1-announce"]),
    ] {
      _ = open(["-demo"] + screen + huge)
      picture("huge-\(name)")
    }
  }

  func testSidewaysAndInEnglish() {
    let english = ["-prayerLocale", "en-US", "-auxilium", "true", "-appearance", "dark"]
    for (name, screen) in [
      ("today", ["today"]), ("pray", ["pray", "-set", "joyful", "-step", "d1-hail-mary-2"]),
      ("announce", ["pray", "-set", "joyful", "-step", "d1-announce"]), ("journal", ["journal"]),
      ("lesson", ["lesson"]), ("auxilium", ["auxilium"]),
    ] {
      _ = open(["-demo"] + screen + english, language: "en")
      picture("english-\(name)")
      XCUIDevice.shared.orientation = .landscapeLeft
      picture("wide-\(name)")
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func testEveryStyle() {
    for skin in ["silence", "mayores", "trazo", "manuscript", "glass", "maestros", "guadalupana", "kids"] {
      _ = open(["-demo", "pray", "-set", "joyful", "-step", "d1-our-father", "-skin", skin])
      picture("skin-\(skin)")
    }
  }
}
