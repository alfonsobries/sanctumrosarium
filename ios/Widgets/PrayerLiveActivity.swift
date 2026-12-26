import ActivityKit
import AppIntents
import RosaryKit
import SwiftUI
import WidgetKit

struct PrayerLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: PrayerActivity.self) { context in
      LockScreenPrayer(state: context.state, skin: Skin[context.attributes.skin])
        .widgetURL(URL(string: "sanctamaria://pray"))
    } dynamicIsland: { context in
      let theme = Theme(skin: Skin[context.attributes.skin], isDark: true)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Image("Rosary").font(.title2).foregroundStyle(theme.accent).padding(.leading, 6)
        }
        DynamicIslandExpandedRegion(.trailing) { TurnButton(steps: 1, theme: theme) }
        DynamicIslandExpandedRegion(.center) {
          VStack(spacing: 2) {
            Text(context.state.mystery).font(.headline).lineLimit(1)
            Text(context.state.prayer).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
          }
        }
        DynamicIslandExpandedRegion(.bottom) {
          BeadRow(state: context.state.beads, scale: 1.4).environment(\.theme, theme).padding(.top, 6)
        }
      } compactLeading: {
        Image("Rosary").foregroundStyle(theme.accent)
      } compactTrailing: {
        count(context.state).foregroundStyle(theme.accent)
      } minimal: {
        count(context.state).foregroundStyle(theme.accent)
      }
      .widgetURL(URL(string: "sanctamaria://pray"))
    }
  }

  @ViewBuilder private func count(_ state: PrayerActivity.ContentState) -> some View {
    if state.opening == nil, let current = state.current {
      Text(current, format: .number).monospacedDigit().accessibilityLabel(state.prayer)
    } else {
      Image("Decade").accessibilityLabel(state.prayer)
    }
  }
}

private struct LockScreenPrayer: View {
  @Environment(\.colorScheme) private var scheme
  let state: PrayerActivity.ContentState
  let skin: Skin

  var body: some View {
    let theme = Theme(skin: skin, isDark: scheme == .dark)
    HStack(spacing: 12) {
      TurnButton(steps: -1, theme: theme)
      VStack(spacing: 6) {
        Text(state.mystery).font(.headline).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
        Text(state.prayer).font(.subheadline).foregroundStyle(theme.muted).lineLimit(1)
        BeadRow(state: state.beads, scale: 1.15)
      }
      .frame(maxWidth: .infinity)
      TurnButton(steps: 1, theme: theme)
    }
    .foregroundStyle(theme.foreground)
    .environment(\.theme, theme)
    .padding(16)
    .activityBackgroundTint(theme.background)
    .activitySystemActionForegroundColor(theme.accent)
  }
}

private struct TurnButton: View {
  let steps: Int
  let theme: Theme

  var body: some View {
    Button(intent: TurnPageIntent(steps)) {
      Image(systemName: steps > 0 ? "chevron.forward" : "chevron.backward").font(.title3.weight(.semibold))
        .frame(width: 46, height: 46)
        .foregroundStyle(steps > 0 ? theme.accentForeground : theme.foreground)
        .background(steps > 0 ? theme.accent : theme.surfaceRaised, in: .circle)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(steps > 0 ? "pray.next" : "pray.previous"))
  }
}
