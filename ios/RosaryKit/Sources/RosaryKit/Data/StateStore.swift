import Foundation

/// The settings and the Rosary in progress, each in its own small file.
///
/// The first time, both come from the key-value database that versions up to 1.x kept. That
/// database is only read, never changed.
public struct StateStore: Sendable {
  /// Where versions up to 1.x left their data, inside the documents folder.
  public struct Legacy: Sendable {
    public let directory: URL

    public init(documents: URL) {
      directory = documents.appending(path: "SQLite")
    }

    public var journal: URL { directory.appending(path: "journal.db") }
    var storage: URL { directory.appending(path: "ExpoSQLiteStorage") }

    /// Nil when that version never stored the key. Throws when the file is there but cannot
    /// be read, which must not be taken for a new install.
    func read<State: Decodable>(_ key: String, as: State.Type) throws -> State? {
      guard FileManager.default.fileExists(atPath: storage.path(percentEncoded: false)) else {
        return nil
      }
      let database = try Database(storage, creating: false)
      let hasTable = try !database.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'storage'").isEmpty
      guard hasTable,
        let text = try database.query("SELECT value FROM storage WHERE key = ?", [.text(key)]).first?["value"]?.text
      else {
        return nil
      }
      return try? StateStore.decoder.decode(Envelope<State>.self, from: Data(text.utf8)).state
    }

    private struct Envelope<State: Decodable>: Decodable {
      let state: State?
    }
  }

  private let directory: URL
  private let legacy: Legacy?

  public init(directory: URL, legacy: Legacy?) {
    self.directory = directory
    self.legacy = legacy
  }

  static var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      guard let date = Timestamp.parse(text) else {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not an instant: \(text)"))
      }
      return date
    }
    return decoder
  }

  private static var encoder: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .custom { date, encoder in
      var value = encoder.singleValueContainer()
      try value.encode(Timestamp.format(date))
    }
    return encoder
  }

  public func settings() throws -> Settings {
    if let settings: Settings = try stored("settings") {
      return settings
    }
    let settings = try legacy?.read("settings", as: Settings.self) ?? Settings()
    try save(settings)
    return settings
  }

  public func save(_ settings: Settings) throws {
    try write(settings, "settings")
  }

  public func session() throws -> SavedSession? {
    if FileManager.default.fileExists(atPath: file("session").path(percentEncoded: false)) {
      do {
        let state: OptionalSession? = try stored("session")
        return state?.session
      } catch is DecodingError {
        // A damaged place in the prayer has nothing to go back to.
        return nil
      }
    }
    let session = try legacy?.read("session", as: SavedSession.self)
    try save(session)
    return session
  }

  /// Nil records that nothing is in progress, so an old session is not imported again.
  public func save(_ session: SavedSession?) throws {
    try write(OptionalSession(session: session), "session")
  }

  private struct OptionalSession: Codable {
    let session: SavedSession?
  }

  private func file(_ name: String) -> URL {
    directory.appending(path: "\(name).json")
  }

  /// Nil when there is no file. Throws when there is one that cannot be read, damaged or as
  /// before the first unlock: taking that for an empty one would end up replacing it.
  private func stored<State: Decodable>(_ name: String) throws -> State? {
    guard FileManager.default.fileExists(atPath: file(name).path(percentEncoded: false)) else {
      return nil
    }
    let data = try Data(contentsOf: file(name))
    return try Self.decoder.decode(State.self, from: data)
  }

  private func write(_ state: some Encodable, _ name: String) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Self.encoder.encode(state).write(to: file(name), options: .atomic)
  }
}
