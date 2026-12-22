import Foundation
import RosaryKit

/// Files shipped inside the app.
nonisolated enum Media {
  /// The widgets live inside the app, in `PlugIns`, and read the app's own files.
  private static let root = {
    let bundle = Bundle.main.bundleURL
    return bundle.pathExtension == "appex" ? bundle.deletingLastPathComponent().deletingLastPathComponent() : bundle
  }()

  static let content = root.appending(path: "content")
  static let fonts = root.appending(path: "fonts")
  static let silence = root.appending(path: "audio/silence.mp3")

  static func mystery(_ artwork: Artwork) -> URL {
    root.appending(path: "mysteries/\(artwork.file)")
  }

  static func texture(_ name: String, dark: Bool) -> URL {
    root.appending(path: "textures/\(name)-\(dark ? "dark" : "light").jpg")
  }

  /// A folder of recordings with its manifest.
  struct Pack: Sendable {
    let manifest: AudioManifest
    private let directory: URL

    init?(_ name: String) {
      directory = root.appending(path: "audio/\(name)")
      guard let data = try? Data(contentsOf: directory.appending(path: "manifest.json")),
        let manifest = try? JSONDecoder().decode(AudioManifest.self, from: data)
      else {
        return nil
      }
      self.manifest = manifest
      files = Set(manifest.tracks.values.map(\.file))
    }

    private let files: Set<String>

    func url(_ file: String) -> URL? {
      files.contains(file) ? directory.appending(path: file) : nil
    }

    static func rosary(_ locale: PrayerLocale) -> Pack? { Pack(locale.rawValue) }
    static func scripture(_ locale: PrayerLocale) -> Pack? { Pack("scripture-\(locale.scriptureLanguage)") }
    static func auxilium(_ locale: PrayerLocale) -> Pack? { Pack("auxilium-\(locale.scriptureLanguage)") }
  }
}
