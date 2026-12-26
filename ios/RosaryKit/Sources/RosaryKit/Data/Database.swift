import Foundation
import SQLite3

public struct DatabaseError: LocalizedError {
  public let code: Int32
  public let message: String

  public var errorDescription: String? { "SQLite \(code): \(message)" }
}

/// The little of SQLite the app needs. Not thread safe: each connection stays in one place.
final class Database {
  enum Value: Equatable {
    case text(String)
    case integer(Int)
    case null

    var text: String? {
      if case let .text(value) = self { value } else { nil }
    }

    var integer: Int? {
      if case let .integer(value) = self { value } else { nil }
    }
  }

  typealias Row = [String: Value]

  private var handle: OpaquePointer?

  /// - Parameter creating: false fails when the file does not exist.
  init(_ url: URL, creating: Bool = true) throws {
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX | (creating ? SQLITE_OPEN_CREATE : 0)
    let code = sqlite3_open_v2(url.path(percentEncoded: false), &handle, flags, nil)
    guard code == SQLITE_OK else {
      let error = failure(code)
      sqlite3_close_v2(handle)
      handle = nil
      throw error
    }
    sqlite3_busy_timeout(handle, 5000)
  }

  deinit {
    sqlite3_close_v2(handle)
  }

  /// Runs one or more statements that take no values.
  func execute(_ sql: String) throws {
    let code = sqlite3_exec(handle, sql, nil, nil, nil)
    guard code == SQLITE_OK else {
      throw failure(code)
    }
  }

  @discardableResult
  func query(_ sql: String, _ values: [Value] = []) throws -> [Row] {
    var statement: OpaquePointer?
    let prepared = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
    defer { sqlite3_finalize(statement) }
    guard prepared == SQLITE_OK else {
      throw failure(prepared)
    }
    for (offset, value) in values.enumerated() {
      let index = Int32(offset + 1)
      let bound =
        switch value {
        case let .text(text):
          // SQLITE_TRANSIENT: SQLite copies the string before the call returns.
          sqlite3_bind_text(statement, index, text, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        case let .integer(number): sqlite3_bind_int64(statement, index, Int64(number))
        case .null: sqlite3_bind_null(statement, index)
        }
      guard bound == SQLITE_OK else {
        throw failure(bound)
      }
    }
    var rows: [Row] = []
    while true {
      let code = sqlite3_step(statement)
      if code == SQLITE_DONE {
        return rows
      }
      guard code == SQLITE_ROW else {
        throw failure(code)
      }
      var row: Row = [:]
      for column in 0..<sqlite3_column_count(statement) {
        row[String(cString: sqlite3_column_name(statement, column))] =
          switch sqlite3_column_type(statement, column) {
          case SQLITE_NULL: .null
          case SQLITE_INTEGER: .integer(Int(sqlite3_column_int64(statement, column)))
          default: .text(sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "")
          }
      }
      rows.append(row)
    }
  }

  func transaction(_ work: () throws -> Void) throws {
    try execute("BEGIN IMMEDIATE")
    do {
      try work()
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  private func failure(_ code: Int32) -> DatabaseError {
    DatabaseError(code: code, message: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Could not open")
  }
}
