import XCTest

@MainActor
final class HingeTests: XCTestCase {
  /// Opening an iPhone Duo halfway through a prayer keeps the place. With TEST_RUNNER_KEEP_OPEN=1
  /// the device stays open, for the store captures of its inner screen.
  func testOpeningTheDeviceKeepsThePlace() throws {
    // The iOS 27.1 simulator has a hinge that a test cannot move.
    guard #available(iOS 27.3, *) else { throw XCTSkip("This simulator cannot be opened from a test") }
    guard let hinge = XCUIDevice.shared.hinge else { throw XCTSkip("Only iPhone Duo opens") }
    if ProcessInfo.processInfo.environment["KEEP_OPEN"] == nil {
      addTeardownBlock { @MainActor in hinge.angle = 0 }
    }
    let app = XCUIApplication.open(["-demo", "pray", "-set", "luminous", "-step", "d1-hail-mary-2"])
    let place = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '2 de 10'")).firstMatch
    XCTAssert(place.waitForExistence(timeout: 20))
    hinge.angle = .pi
    XCTAssert(place.waitForExistence(timeout: 20))
    XCTAssert(app.buttons["Siguiente"].firstMatch.wait(for: \.isHittable, toEqual: true, timeout: 20))
  }
}
