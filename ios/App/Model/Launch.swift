import Foundation
import RosaryKit

extension AppModel {
  /// The app on this device's own data. Development builds can also open on demo data, in any
  /// state, without touching it: see `DemoLaunch`.
  static func launch() -> AppModel {
    // Shipped inside the app and read by the tests: without it there is nothing to pray.
    let content = try! RosaryContent(directory: Media.content)
    #if DEBUG
      if let demo = DemoLaunch(ProcessInfo.processInfo.arguments) {
        return demo.model(content)
      }
    #endif
    let legacy = StateStore.Legacy(documents: .documentsDirectory)
    let store = StateStore(directory: .applicationSupportDirectory.appending(path: "State"), legacy: legacy)
    let journal: Journal?
    do {
      journal = try Journal(at: legacy.journal)
    } catch {
      log.fault("The journal could not be opened: \(error)")
      journal = nil
    }
    return AppModel(content: content, store: store, journal: journal)
  }
}
