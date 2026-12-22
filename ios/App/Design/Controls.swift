import SwiftUI

/// The one main action of a screen.
struct MainButton: View {
  @Environment(\.theme) private var theme
  let title: LocalizedStringResource
  var isProminent = true
  let action: () -> Void

  var body: some View {
    let label = Text(title).text(.headline).multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 34)
    if isProminent {
      Button(action: action) { label.foregroundStyle(theme.accentForeground) }
        .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
    } else {
      Button(action: action) { label.foregroundStyle(theme.foreground) }
        .buttonStyle(.glass).buttonBorderShape(.capsule).controlSize(.large)
    }
  }
}

/// A card that leads somewhere.
struct LinkCard: View {
  @Environment(\.theme) private var theme
  let icon: Image
  let title: LocalizedStringResource
  let detail: String

  var body: some View {
    HStack(spacing: 16) {
      icon.font(.title2).foregroundStyle(theme.accent).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).text(.headline)
        Text(detail).text(.footnote)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(theme.faint)
        .accessibilityHidden(true)
    }
    .padding(16)
    .card()
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
