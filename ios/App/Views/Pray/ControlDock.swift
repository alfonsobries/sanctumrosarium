import RosaryKit
import SwiftUI

/// The controls under the prayer: the decade's beads, and the main action between previous
/// and next. Every action appears once: praying by hand, the main button moves on.
struct ControlDock: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  let prayer: PrayerModel

  var body: some View {
    let isListening = prayer.isListening
    GlassEffectContainer(spacing: 10) {
      VStack(spacing: 10) {
        BeadRow(state: prayer.steps.beads(at: prayer.position))
          .padding(.horizontal, 12)
          .frame(height: 32)
          .glassEffect(.regular.tint(theme.surfaceRaised.opacity(0.6)))
        HStack(spacing: 22) {
          Button(.prayPrevious, systemImage: isListening ? "backward.end.fill" : "chevron.backward") {
            prayer.previous()
          }
          .buttonStyle(Round(size: 52))
          .disabled(prayer.position == 0)
          main(isListening)
          if isListening {
            Button(.prayNext, systemImage: "forward.end.fill") { prayer.next() }.buttonStyle(Round(size: 52))
          }
        }
      }
    }
    .labelStyle(.iconOnly)
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .frame(maxWidth: .infinity)
    .padding(.top, 28)
    .padding(.bottom, 8)
    // Long prayers fade out under the controls instead of running behind them.
    .background {
      LinearGradient(
        stops: [
          .init(color: theme.background.opacity(0), location: 0), .init(color: theme.background.opacity(0.97), location: 0.32),
        ], startPoint: .top, endPoint: .bottom
      )
      .ignoresSafeArea().allowsHitTesting(false)
    }
  }

  @ViewBuilder private func main(_ isListening: Bool) -> some View {
    let isPlaying = app.player.isPlaying
    Button {
      prayer.advance()
    } label: {
      if isListening, app.player.availability == .loading {
        ProgressView().tint(theme.accentForeground)
      } else if isListening {
        Label(isPlaying ? .prayPause : .prayPlay, systemImage: isPlaying ? "pause.fill" : "play.fill")
          .contentTransition(.symbolEffect(.replace))
      } else {
        Label(.prayNext, systemImage: "chevron.forward")
      }
    }
    .buttonStyle(Round(size: 64, isProminent: true))
  }

  private struct Round: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    let size: CGFloat
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .font(.system(size: size * 0.36, weight: .semibold))
        .foregroundStyle(isProminent ? theme.accentForeground : theme.foreground)
        .opacity(isEnabled ? 1 : 0.35)
        .frame(width: size, height: size)
        .contentShape(.circle)
        .glassEffect(
          .regular.tint(isProminent ? theme.accent : theme.surfaceRaised.opacity(0.6)).interactive(isEnabled),
          in: .circle)
    }
  }
}
