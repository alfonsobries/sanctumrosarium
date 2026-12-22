import RosaryKit
import SwiftUI

extension Color {
  init(_ hex: UInt32) {
    self.init(
      .sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
  }
}

/// The skin in use, resolved for the current scheme.
struct Theme {
  let skin: Skin
  let isDark: Bool

  private var palette: Palette { isDark ? skin.dark : skin.light }

  var background: Color { Color(palette.background) }
  var surface: Color { Color(palette.surface) }
  var surfaceRaised: Color { Color(palette.surfaceRaised) }
  var foreground: Color { Color(palette.foreground) }
  var muted: Color { Color(palette.muted) }
  var faint: Color { Color(palette.faint) }
  var border: Color { Color(palette.border) }
  var accent: Color { Color(palette.accent) }
  var accentForeground: Color { Color(palette.accentForeground) }
  var rubric: Color { Color(palette.rubric) }
  var bead: Color { Color(palette.bead) }
  var beadDone: Color { Color(palette.beadDone) }

  var card: RoundedRectangle { RoundedRectangle(cornerRadius: skin.radius, style: .continuous) }

  func artwork(_ mysteryID: String?) -> Artwork? {
    guard let mysteryID, let style = skin.artwork else {
      return nil
    }
    return Artwork.of(mysteryID, style: style)
  }
}

extension EnvironmentValues {
  @Entry var theme = Theme(skin: Skin[.simple], isDark: false)
}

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

/// The page every screen sits on: the skin's colour, and its material when it has one.
struct Page: View {
  @Environment(\.theme) private var theme

  var body: some View {
    theme.background
      .overlay {
        if let texture = theme.skin.texture {
          LocalImage(url: Media.texture(texture, dark: theme.isDark))
        }
      }
      .clipped()
      .ignoresSafeArea()
      .accessibilityHidden(true)
  }
}

enum TextRole {
  case display, title, headline, body, callout, footnote, caption, eyebrow
  /// The words being prayed, at the size the person chose.
  case prayer(Settings.TextSize, delta: CGFloat = 0, italic: Bool = false)
  /// Prayers and scripture set as reading material.
  case scripture(CGFloat, italic: Bool = false)

  fileprivate var metrics: (size: CGFloat, line: CGFloat, relative: Font.TextStyle) {
    switch self {
    case .display: (34, 40, .largeTitle)
    case .title: (26, 32, .title)
    case .headline: (17, 22, .headline)
    case .body: (17, 24, .body)
    case .callout: (16, 21, .callout)
    case .footnote: (13, 18, .footnote)
    case .caption, .eyebrow: (12, 16, .caption)
    case let .prayer(size, delta, _):
      switch size {
      case .regular: (22 + delta, 32 + delta, .body)
      case .large: (26 + delta, 37 + delta, .body)
      case .larger: (31 + delta, 43 + delta, .body)
      }
    case let .scripture(size, _): (size, size * 1.46, .body)
    }
  }
}

private struct RoleStyle: ViewModifier {
  @Environment(\.theme) private var theme
  @ScaledMetric private var unit: CGFloat
  let role: TextRole

  init(_ role: TextRole) {
    self.role = role
    _unit = ScaledMetric(wrappedValue: 1, relativeTo: role.metrics.relative)
  }

  func body(content: Content) -> some View {
    let scale = unit * theme.skin.textScale
    let size = role.metrics.size * scale
    let styled = content.font(font(size)).lineHeight(.exact(points: role.metrics.line * scale))
    switch role {
    case .eyebrow: styled.textCase(.uppercase).tracking(1.2).foregroundStyle(theme.muted)
    case .footnote, .caption: styled.foregroundStyle(theme.muted)
    default: styled
    }
  }

  private func font(_ size: CGFloat) -> Font {
    let fonts = theme.skin.fonts
    func ui(_ weight: Font.Weight) -> Font {
      fonts.ui.map { .custom($0, fixedSize: size).weight(weight) } ?? .system(size: size, weight: weight)
    }
    return switch role {
    case .display, .title: .custom(fonts.display, fixedSize: size)
    case .headline, .eyebrow: ui(.semibold)
    case .body, .callout, .footnote, .caption: ui(.regular)
    case let .prayer(_, _, italic), let .scripture(_, italic):
      .custom(italic ? fonts.prayerItalic : fonts.prayer, fixedSize: size)
    }
  }
}

extension View {
  func text(_ role: TextRole) -> some View { modifier(RoleStyle(role)) }

  /// A readable column, centred, so a screen holds together on a wide display.
  func readableWidth(_ width: CGFloat = 680) -> some View {
    frame(maxWidth: width).frame(maxWidth: .infinity)
  }

  func card() -> some View { modifier(CardStyle()) }
}

private struct CardStyle: ViewModifier {
  @Environment(\.theme) private var theme

  func body(content: Content) -> some View {
    content.background(theme.surface, in: theme.card).clipShape(theme.card)
  }
}
