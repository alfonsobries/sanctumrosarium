import Foundation
import RosaryKit
import WatchConnectivity

/// The phone's side of the watch.
///
/// The settings, what was prayed today and which recordings to hold travel together as the
/// application context, so only the latest state arrives. The watch reports which files it
/// has, and sending is a reconciliation that can run any time. Sessions prayed on the watch
/// are kept here until they are in the journal, so none is lost if the app closes.
nonisolated final class WatchLink: NSObject, @unchecked Sendable {
  /// Stored by every version: messages received and not yet in the journal. Each keeps its own
  /// key, so one that arrives while an earlier one is being saved is not lost with it.
  private static let pendingKey = "watch-bridge.pending"

  private struct File {
    let name: String
    let url: URL
    let size: Int
  }

  private struct Pack {
    let locale: String
    /// Nil when the language has no recordings: the watch prays it without.
    let version: String?
    let manifest: URL?
    let files: [File]
  }

  // Everything below is only touched on this queue.
  private let queue = DispatchQueue(label: "app.sanctamaria.watch")
  private var settings: [String: Any]?
  private var today: [String: Any]?
  private var pack: Pack?
  private let onEntries: @Sendable () -> Void

  /// - Parameter onEntries: there are sessions waiting in `pending`.
  init(onEntries: @escaping @Sendable () -> Void) {
    self.onEntries = onEntries
    super.init()
    if WCSession.isSupported() {
      WCSession.default.delegate = self
      WCSession.default.activate()
    }
  }

  func send(settings: sending [String: Any], today: sending [String: Any]) {
    queue.async { [settings, today] in
      self.settings = settings
      self.today = today
      self.flush()
    }
  }

  func hold(_ plan: WatchPack?, locale: PrayerLocale, url: @escaping @Sendable (String) -> URL?) {
    queue.async {
      guard let plan else {
        self.pack = Pack(locale: locale.rawValue, version: nil, manifest: nil, files: [])
        return self.flush()
      }
      if self.pack?.version != plan.version {
        let files = plan.files.compactMap { name -> File? in
          guard let url = url(name), let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            return nil
          }
          return File(name: name, url: url, size: size)
        }
        guard files.count == plan.files.count, let manifest = Self.write(plan, files) else {
          return
        }
        self.pack = Pack(locale: locale.rawValue, version: plan.version, manifest: manifest, files: files)
      }
      self.flush()
    }
  }

  /// Messages from the watch that are not in the journal yet, valid or not.
  func pending() -> [String: JournalEntry?] {
    queue.sync { stored.mapValues(WatchMessages.entry) }
  }

  func acknowledge(_ key: String) {
    queue.async { self.stored[key] = nil }
  }

  private var stored: [String: [String: Any]] {
    get { UserDefaults.standard.dictionary(forKey: Self.pendingKey) as? [String: [String: Any]] ?? [:] }
    set { UserDefaults.standard.set(newValue, forKey: Self.pendingKey) }
  }

  // MARK: - Sending

  private func flush() {
    guard WCSession.isSupported() else {
      return
    }
    let session = WCSession.default
    guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else {
      return
    }
    var context: [String: Any] = [:]
    context["settings"] = settings
    context["today"] = today
    if let pack {
      var offer: [String: Any] = ["locale": pack.locale]
      if let version = pack.version {
        offer["version"] = version
        offer["bytes"] = pack.files.reduce(0) { $0 + $1.size }
        offer["files"] = pack.files.map { ["name": $0.name, "size": $0.size] }
      }
      context["pack"] = offer
    }
    if !context.isEmpty {
      try? session.updateApplicationContext(context)
    }
    reconcile(session)
  }

  /// Sends whatever files of the wanted pack the watch neither has nor is receiving.
  private func reconcile(_ session: WCSession) {
    guard let pack else {
      return
    }
    var inFlight = Set<String>()
    for transfer in session.outstandingFileTransfers {
      let metadata = transfer.file.metadata ?? [:]
      if let version = pack.version, metadata["version"] as? String == version, let name = metadata["name"] as? String {
        inFlight.insert(name)
      } else {
        transfer.cancel()
      }
    }
    guard let version = pack.version, let manifest = pack.manifest else {
      return
    }
    let report = session.receivedApplicationContext["pack"] as? [String: Any] ?? [:]
    let isSame = report["version"] as? String == version
    if isSame, report["complete"] as? Bool == true {
      return
    }
    let received = Set(isSame ? report["received"] as? [String] ?? [] : []).union(inFlight)
    if !received.contains("pack.json") {
      session.transferFile(
        manifest, metadata: ["locale": pack.locale, "version": version, "kind": "pack-manifest", "name": "pack.json"])
    }
    for file in pack.files where !received.contains(file.name) {
      session.transferFile(
        file.url,
        metadata: [
          "locale": pack.locale, "version": version, "kind": "pack-file", "name": file.name, "size": file.size,
        ])
    }
  }

  private static func write(_ plan: WatchPack, _ files: [File]) -> URL? {
    struct Manifest: Encodable {
      struct File: Encodable {
        let name: String
        let size: Int
      }

      let locale: String
      let version: String
      let parts: [String: [WatchPack.Part]]
      let files: [File]
    }
    let directory = URL.applicationSupportDirectory.appending(path: "watch-pack")
    let url = directory.appending(path: "\(plan.locale.rawValue)-\(plan.version).json")
    let manifest = Manifest(
      locale: plan.locale.rawValue, version: plan.version, parts: plan.parts,
      files: files.map { .init(name: $0.name, size: $0.size) })
    do {
      try? FileManager.default.removeItem(at: directory)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try JSONEncoder().encode(manifest).write(to: url, options: .atomic)
      return url
    } catch {
      return nil
    }
  }
}

nonisolated extension WatchLink: WCSessionDelegate {
  func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
    queue.async { self.flush() }
  }

  func sessionDidBecomeInactive(_ session: WCSession) {}

  // Switching to another paired watch deactivates the session; activate again for it.
  func sessionDidDeactivate(_ session: WCSession) {
    session.activate()
  }

  func sessionWatchStateDidChange(_ session: WCSession) {
    queue.async { self.flush() }
  }

  // The watch reports which files it holds: send what is still missing.
  func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
    queue.async { self.flush() }
  }

  func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
    guard userInfo["type"] as? String == "journal-entry", let entry = userInfo["entry"] as? [String: Any],
      let id = entry["id"] as? String
    else {
      return
    }
    let box = Received(entry: entry)
    queue.sync { stored["\(id) \(UUID().uuidString)"] = box.entry }
    onEntries()
  }

  private struct Received: @unchecked Sendable {
    let entry: [String: Any]
  }
}
