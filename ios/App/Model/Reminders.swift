import Foundation
import Observation
import RosaryKit
import UserNotifications

/// The daily notifications the settings ask for. Their identifiers are the ones every
/// version has used, so an update replaces the old ones instead of doubling them.
@Observable
final class Reminders: NSObject {
  private(set) var isDenied = false
  /// A tap can launch the app, and arrive before there is a screen to open.
  @ObservationIgnored var onOpen: ((URL) -> Void)? {
    didSet {
      if let url = pending {
        pending = nil
        onOpen?(url)
      }
    }
  }
  @ObservationIgnored private var pending: URL?
  @ObservationIgnored private var syncing: Task<Void, Never>?
  @ObservationIgnored private let center = UNUserNotificationCenter.current()

  override init() {
    super.init()
    center.delegate = self
  }

  struct Reminder: Equatable {
    let id: String
    let minutes: Int
    let url: URL
  }

  static func wanted(_ settings: Settings) -> [Reminder] {
    var reminders: [Reminder] = []
    if settings.rosaryReminder {
      reminders.append(.init(id: "rosary", minutes: settings.rosaryReminderAt, url: URL(string: "sanctamaria://today")!))
    }
    if settings.auxilium, settings.auxiliumReminder {
      reminders.append(
        .init(id: "auxilium", minutes: settings.auxiliumReminderAt, url: URL(string: "sanctamaria://auxilium")!))
    }
    return reminders
  }

  /// Asked when a reminder is turned on, never before.
  func askPermission(then settings: Settings) async {
    _ = try? await center.requestAuthorization(options: [.alert, .sound])
    sync(settings)
  }

  func sync(_ settings: Settings) {
    let wanted = Self.wanted(settings)
    syncing?.cancel()
    syncing = Task {
      let status = await center.notificationSettings().authorizationStatus
      isDenied = status == .denied
      guard !Task.isCancelled else {
        return
      }
      center.removePendingNotificationRequests(withIdentifiers: ["rosary", "auxilium"])
      guard status == .authorized || status == .provisional else {
        return
      }
      for reminder in wanted {
        let content = UNMutableNotificationContent()
        content.title = Copy.text("reminders.\(reminder.id).title")
        content.body = Copy.text("reminders.\(reminder.id).body")
        content.sound = .default
        content.userInfo = ["url": reminder.url.absoluteString]
        let time = DateComponents(hour: reminder.minutes / 60, minute: reminder.minutes % 60)
        await add(
          UNNotificationRequest(
            identifier: reminder.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true)))
      }
    }
  }

  /// Right after the permission is given for the first time, the system can still refuse the
  /// request for a moment: without another try, the first notice would never come.
  private func add(_ request: UNNotificationRequest) async {
    for wait in [0.5, 1, 2, 4, 0] {
      do {
        return try await center.add(request)
      } catch {
        AppModel.log.error("The reminder \(request.identifier) was refused: \(error)")
      }
      guard wait > 0, (try? await Task.sleep(for: .seconds(wait))) != nil else {
        return
      }
    }
  }
}

/// UIKit takes the answer on the main thread only. The async forms of these methods give it
/// from another one, and the app would close.
extension Reminders: UNUserNotificationCenterDelegate {
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let screen = response.notification.request.identifier == "auxilium" ? "auxilium" : "today"
    nonisolated(unsafe) let completionHandler = completionHandler
    DispatchQueue.main.async {
      if let url = URL(string: "sanctamaria://\(screen)") {
        if let onOpen = self.onOpen {
          onOpen(url)
        } else {
          self.pending = url
        }
      }
      completionHandler()
    }
  }
}
