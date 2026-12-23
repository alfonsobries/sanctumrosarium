import RosaryKit
import SwiftUI

/// Resolves the theme from the settings and the scheme, for everything inside.
struct Themed<Content: View>: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var scheme
  @ViewBuilder let content: Content

  var body: some View {
    let theme = Theme(skin: Skin[app.settings.skin], isDark: scheme == .dark)
    content
      .environment(\.theme, theme)
      .tint(theme.accent)
      .foregroundStyle(theme.foreground)
  }
}
