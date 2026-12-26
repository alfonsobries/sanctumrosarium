import ActivityKit
import Foundation
import RosaryKit

/// Keeps the lock screen in step with a Rosary prayed by hand.
final class PrayerActivityController {
  /// One from a previous launch is taken up, not doubled.
  private var isShown = !Activity<PrayerActivity>.activities.isEmpty
  /// Changes reach the system one after another, so an old bead never lands last.
  private var last: Task<Void, Never>?

  func show(_ state: PrayerActivity.ContentState, skin: SkinID) {
    let content = ActivityContent(state: state, staleDate: Date(timeIntervalSinceNow: 60 * 60))
    if isShown {
      enqueue { await $0.update(content) }
    } else if ActivityAuthorizationInfo().areActivitiesEnabled {
      isShown = (try? Activity.request(attributes: PrayerActivity(skin: skin), content: content)) != nil
    }
  }

  /// Ends every one, also those a previous launch left behind.
  func end() {
    isShown = false
    enqueue { await $0.end(nil, dismissalPolicy: .immediate) }
  }

  private func enqueue(_ change: @escaping @Sendable (Activity<PrayerActivity>) async -> Void) {
    let ids = Activity<PrayerActivity>.activities.map(\.id)
    guard !ids.isEmpty else {
      return
    }
    last = Task { [last] in
      await last?.value
      await Self.apply(change, to: ids)
    }
  }

  private nonisolated static func apply(
    _ change: @Sendable (Activity<PrayerActivity>) async -> Void, to ids: [String]
  ) async {
    for activity in Activity<PrayerActivity>.activities where ids.contains(activity.id) {
      await change(activity)
    }
  }
}
