import XCTest

@MainActor
extension XCUIApplication {
  /// Opens the app in one state, as `DemoLaunch` describes it.
  static func open(_ arguments: [String], language: String = "es") -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments =
      arguments + ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "es" ? "es_MX" : "en_US"]
    app.launch()
    // Right after installing, the system may start the app on its own, without the arguments.
    if !arguments.contains("welcome"), app.buttons["Ya sé rezarlo"].exists || app.buttons["I know how to pray it"].exists {
      app.launch()
    }
    return app
  }
}
